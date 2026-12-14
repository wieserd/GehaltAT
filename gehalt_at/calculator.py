"""Austrian payroll, social security (ASVG), income tax (§ 33 EStG), special payments (§ 67 EStG),
allowances (§ 68, § 26, § 3 / § 124 EStG), and termination settlement calculator (1:1 port of AustrianPayrollCalculator.swift).
"""

from __future__ import annotations

import calendar as std_calendar
import math
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP

from gehalt_at.models import (
    AliquotierungBasis,
    AnnualPayrollResult,
    Bundesland,
    Gehaltsmodell,
    Kuendigungsart,
    LohnzettelBreakdown,
    MonthlyPayrollResult,
    MonthlyPayslipResult,
    SalaryInput,
    SonderzahlungItemResult,
    SonderzahlungenSummary,
    SVBreakdown,
    SZBemessungsModus,
    TerminationInput,
    TerminationResult,
    UrlaubsersatzleistungResult,
    UrlaubsjahrModus,
)
from gehalt_at.tax_year_parameters import AUSTRIA_2026, TaxYearParameters


def round_cents(value: float) -> float:
    """Rounds to nearest cent, ties away from zero (matching Swift Double.rounded(.toNearestOrAwayFromZero))."""
    scaled = value * 100.0
    rounded = int(Decimal.from_float(scaled).to_integral_value(rounding=ROUND_HALF_UP))
    result = rounded / 100.0
    return 0.0 if result == 0.0 else result


def _days_in_month(year: int, month: int) -> int:
    return std_calendar.monthrange(year, month)[1]


def _days_inclusive(start: date, end: date) -> int:
    return (end - start).days + 1


def _safe_date(year: int, month: int, day: int) -> date:
    max_day = _days_in_month(year, month)
    return date(year, month, min(day, max_day))


def _add_one_year_minus_one_day(start: date) -> date:
    """Equivalent to Calendar.date(byAdding: DateComponents(year: 1, day: -1), to: start)."""
    next_year = start.year + 1
    max_day = _days_in_month(next_year, start.month)
    one_year_later = date(next_year, start.month, min(start.day, max_day))
    return one_year_later - timedelta(days=1)


@dataclass
class _RawSZItem:
    label: str
    gross: float
    within_j6: float
    ueberhang: float
    sv: SVBreakdown
    taxable_within_j6: float
    tax_beguenstigt_raw: float
    tax_ueberhang: float


class AustrianPayrollCalculator:
    """Calculator for Austrian payroll, social security, special payments, termination, and monthly payslips."""

    def __init__(self, params: TaxYearParameters = AUSTRIA_2026) -> None:
        self.params = params

    @staticmethod
    def round_cents(value: float) -> float:
        return round_cents(value)

    # MARK: - § 68 Abs. 2 EStG Überstundenzuschläge aus ÜP / All-In

    def calculate_auto_paragraph68_abs2(self, input_data: SalaryInput) -> float:
        """Calculates tax-free § 68 Abs. 2 EStG overtime surcharge embedded in ÜP or All-In."""
        if (
            not input_data.auto_extract_paragraph68_abs2
            or input_data.gehaltsmodell == Gehaltsmodell.NORMAL
            or input_data.pauschalierte_ueberstunden <= 0.0
            or input_data.uep_oder_all_in_anteil_monat <= 0.0
        ):
            return 0.0

        grundgehalt = input_data.grundgehalt_brutto_monat
        if grundgehalt <= 0.0:
            return 0.0

        teiler = max(1.0, input_data.ueberstunden_teiler)
        stundensatz = grundgehalt / teiler
        zuschlag_50_pro_stunde = stundensatz * 0.50
        capped_hours = min(
            max(0.0, input_data.pauschalierte_ueberstunden),
            self.params.paragraph68_abs2_max_stunden,
        )
        raw_surcharge = capped_hours * zuschlag_50_pro_stunde

        # A 50 % surcharge is at most 1/3 of a 150 % overtime lump sum.
        max_from_overtime_pay = input_data.uep_oder_all_in_anteil_monat / 3.0
        return round_cents(
            min(raw_surcharge, min(self.params.paragraph68_abs2_limit_monat, max_from_overtime_pay))
        )

    # MARK: - Sozialversicherung (ASVG)

    def av_rate(self, contribution_base: float) -> float:
        """Determines the employee unemployment insurance (AV) rate per § 2a AMPFG."""
        sanitized = max(0.0, contribution_base)
        for tier in self.params.av_tiers:
            if sanitized <= tier.upper_bound:
                return tier.rate
        return self.params.av_rate_full

    def calculate_sv_laufend(
        self,
        gross_cash: float,
        sachbezug: float,
        bundesland: Bundesland,
        hbg_cap_override: float | None = None,
        geringfuegig_override: bool | None = None,
    ) -> SVBreakdown:
        """Calculates employee social security deductions for an ongoing monthly salary."""
        total_gross = max(0.0, gross_cash) + max(0.0, sachbezug)
        if total_gross <= 0.0:
            return SVBreakdown.zero()

        is_geringfuegig = (
            geringfuegig_override
            if geringfuegig_override is not None
            else (total_gross <= self.params.geringfuegigkeitsgrenze)
        )
        if is_geringfuegig:
            return SVBreakdown(
                beitragsgrundlage=total_gross,
                is_geringfuegig=True,
                is_capped_at_hbg=False,
                kv=0.0,
                pv=0.0,
                av=0.0,
                av_rate=0.0,
                ak=0.0,
                wf=0.0,
                total=0.0,
            )

        hbg_cap = max(
            0.0, hbg_cap_override if hbg_cap_override is not None else self.params.hbg_laufend_monat
        )
        is_capped = total_gross > hbg_cap
        bgl = min(total_gross, hbg_cap)

        av_r = self.av_rate(bgl)
        wf_rate = self.params.wf_rate_wien if bundesland.is_wien else self.params.wf_rate_standard

        kv = round_cents(bgl * self.params.kv_rate)
        pv = round_cents(bgl * self.params.pv_rate)
        av = round_cents(bgl * av_r)
        ak = round_cents(bgl * self.params.ak_rate)
        wf = round_cents(bgl * wf_rate)
        total = round_cents(kv + pv + av + ak + wf)

        return SVBreakdown(
            beitragsgrundlage=round_cents(bgl),
            is_geringfuegig=False,
            is_capped_at_hbg=is_capped,
            kv=kv,
            pv=pv,
            av=av,
            av_rate=av_r,
            ak=ak,
            wf=wf,
            total=total,
        )

    def calculate_sv_sonderzahlung(
        self,
        gross: float,
        is_geringfuegig: bool,
        remaining_annual_hbg: float,
    ) -> tuple[SVBreakdown, float]:
        """Calculates employee SV deductions for a special payment (exempt from AK & WF)."""
        sanitized_gross = max(0.0, gross)
        if sanitized_gross <= 0.0:
            return (SVBreakdown.zero(), remaining_annual_hbg)

        if is_geringfuegig:
            return (
                SVBreakdown(
                    beitragsgrundlage=sanitized_gross,
                    is_geringfuegig=True,
                    is_capped_at_hbg=False,
                    kv=0.0,
                    pv=0.0,
                    av=0.0,
                    av_rate=0.0,
                    ak=0.0,
                    wf=0.0,
                    total=0.0,
                ),
                remaining_annual_hbg,
            )

        available_hbg = max(0.0, remaining_annual_hbg)
        bgl = min(sanitized_gross, available_hbg)
        is_capped = sanitized_gross > available_hbg
        next_remaining_hbg = round_cents(max(0.0, available_hbg - bgl))

        av_r = self.av_rate(sanitized_gross)

        kv = round_cents(bgl * self.params.kv_rate)
        pv = round_cents(bgl * self.params.pv_rate)
        av = round_cents(bgl * av_r)
        total = round_cents(kv + pv + av)

        breakdown = SVBreakdown(
            beitragsgrundlage=round_cents(bgl),
            is_geringfuegig=False,
            is_capped_at_hbg=is_capped,
            kv=kv,
            pv=pv,
            av=av,
            av_rate=av_r,
            ak=0.0,
            wf=0.0,
            total=total,
        )
        return (breakdown, next_remaining_hbg)

    # MARK: - Einkommensteuer / Lohnsteuer (EStG § 33)

    def calculate_annual_tariff_tax(self, taxable_income: float) -> tuple[float, float]:
        """Calculates annual tariff income tax before tax credits (Absetzbeträge)."""
        income = max(0.0, taxable_income)
        for bracket in self.params.tax_brackets:
            matches_upper = True if bracket.upper_bound is None else (income <= bracket.upper_bound)
            if matches_upper:
                raw_tax = max(0.0, income * bracket.rate - bracket.deduction_constant)
                return (round_cents(raw_tax), bracket.rate)
        return (0.0, 0.0)

    def calculate_annual_credits(self, input_data: SalaryInput) -> float:
        """Calculates annual direct tax credits (Verkehrsabsetzbetrag, Pendlereuro, Familienbonus Plus, AVAB/AEAB)."""
        credits = self.params.verkehrsabsetzbetrag_jahr

        if input_data.pendlerpauschale.value != "keine" and input_data.pendler_km > 0:
            credits += float(input_data.pendler_km) * self.params.pendlereuro_per_km_jahr

        fb_factor = 0.5 if input_data.familienbonus_halb else 1.0
        under18 = float(max(0, input_data.kinder_unter18))
        over18 = float(max(0, input_data.kinder_ab18))
        credits += under18 * self.params.familienbonus_under18_jahr * fb_factor
        credits += over18 * self.params.familienbonus_over18_jahr * fb_factor

        total_children = max(0, input_data.kinder_unter18) + max(0, input_data.kinder_ab18)
        if input_data.alleinverdiener_oder_erzieher and total_children > 0:
            if total_children == 1:
                credits += self.params.avab_1_kind
            elif total_children == 2:
                credits += self.params.avab_2_kinder
            else:
                credits += (
                    self.params.avab_3_kinder
                    + float(total_children - 3) * self.params.avab_zusatz_kind
                )

        return round_cents(credits)

    def calculate_monthly_payroll(self, input_data: SalaryInput) -> MonthlyPayrollResult:
        """Calculates the monthly ongoing salary (laufender Bezug), including ÜP/All-In and all Lohnzettel lines."""
        grundgehalt_brutto = round_cents(input_data.grundgehalt_brutto_monat)
        uep_oder_all_in_anteil = round_cents(input_data.uep_oder_all_in_anteil_monat)
        resultierender_endbetrag_brutto = round_cents(input_data.resultierender_laufend_brutto_monat)

        zulagen68_manuell = round_cents(max(0.0, input_data.zulagen_zuschlaege68_manuell_monat))
        zulagen68_auto = self.calculate_auto_paragraph68_abs2(input_data)
        zulagen68_manuell_steuerfrei = min(zulagen68_manuell, self.params.paragraph68_abs1_limit_monat)
        zulagen68_steuerfrei_gesamt = round_cents(zulagen68_auto + zulagen68_manuell_steuerfrei)

        steuerfrei26 = round_cents(max(0.0, input_data.steuerfrei26_monat))
        steuerfrei3_und124 = round_cents(max(0.0, input_data.steuerfrei3_und124_monat))
        sachbezug = round_cents(max(0.0, input_data.sachbezug_monthly))

        bezuege_ohne26_entgelt = round_cents(
            resultierender_endbetrag_brutto + zulagen68_manuell + steuerfrei3_und124 + sachbezug
        )

        sv_cash_base = round_cents(
            resultierender_endbetrag_brutto
            + zulagen68_manuell
            + (steuerfrei3_und124 if input_data.steuerfrei3_und124_sv_pflichtig else 0.0)
        )
        sv = self.calculate_sv_laufend(
            gross_cash=sv_cash_base,
            sachbezug=sachbezug,
            bundesland=input_data.bundesland,
        )

        pendler_monat = input_data.pendlerpauschale.monthly_amount
        tax_base_monthly = max(
            0.0,
            bezuege_ohne26_entgelt
            - sv.total
            - zulagen68_steuerfrei_gesamt
            - steuerfrei3_und124
            - pendler_monat,
        )
        tax_base_annual = max(
            0.0,
            round_cents(tax_base_monthly * 12.0 - self.params.werbungskostenpauschale_jahr),
        )

        tariff_tax, marginal_rate = self.calculate_annual_tariff_tax(tax_base_annual)
        credits = self.calculate_annual_credits(input_data)
        annual_lst = max(0.0, tariff_tax - credits)
        monthly_lst = round_cents(annual_lst / 12.0)

        gross_cash = round_cents(
            resultierender_endbetrag_brutto + zulagen68_manuell + steuerfrei3_und124 + steuerfrei26
        )
        netto = round_cents(gross_cash - sv.total - monthly_lst)

        monthly_j6 = round_cents(2.0 * (resultierender_endbetrag_brutto + zulagen68_manuell + sachbezug))
        lohnzettel = LohnzettelBreakdown(
            bezuege_ohne26_entgelt=bezuege_ohne26_entgelt,
            zulagen_zuschlaege68=zulagen68_steuerfrei_gesamt,
            steuerfrei26=steuerfrei26,
            steuerfrei3_und124=steuerfrei3_und124,
            sv_beitrag_laufend=sv.total,
            lst_beitrag_laufend=monthly_lst,
            bezuege67_abs1_und2=0.0,
            jahressechstel=monthly_j6,
            ueberhang67_abs1_und2=0.0,
            bezuege67_abs3_bis8=0.0,
            sv_beitrag_sz=0.0,
            lst_beitrag_sz=0.0,
            endbetrag_netto=netto,
        )

        return MonthlyPayrollResult(
            grundgehalt_brutto=grundgehalt_brutto,
            uep_oder_all_in_anteil=uep_oder_all_in_anteil,
            resultierender_endbetrag_brutto=resultierender_endbetrag_brutto,
            zulagen68_auto_aus_uep=zulagen68_auto,
            zulagen68_manuell=zulagen68_manuell,
            zulagen68_steuerfrei_gesamt=zulagen68_steuerfrei_gesamt,
            steuerfrei26=steuerfrei26,
            steuerfrei3_und124=steuerfrei3_und124,
            bezuege_ohne26_entgelt=bezuege_ohne26_entgelt,
            gross_cash=gross_cash,
            sachbezug=sachbezug,
            sv=sv,
            pendlerpauschale_monat=pendler_monat,
            tax_base_monthly=round_cents(tax_base_monthly),
            tax_base_annual=round_cents(tax_base_annual),
            marginal_tax_rate=marginal_rate,
            annual_tariff_tax=tariff_tax,
            annual_credits_total=credits,
            lohnsteuer=monthly_lst,
            netto=netto,
            lohnzettel=lohnzettel,
        )

    # MARK: - Sonderzahlungen (§ 67 EStG)

    def _cumulative_sz_tax(self, taxable_amount: float, running_base: float) -> float:
        if taxable_amount <= self.params.sz_freibetrag:
            return 0.0

        tax = 0.0
        tier1_span = max(0.0, min(taxable_amount, self.params.sz_tier1_limit) - self.params.sz_freibetrag)
        tax += tier1_span * self.params.sz_rate_tier1

        if taxable_amount > self.params.sz_tier1_limit:
            tier2_span = max(
                0.0, min(taxable_amount, self.params.sz_tier2_limit) - self.params.sz_tier1_limit
            )
            tax += tier2_span * self.params.sz_rate_tier2

        if taxable_amount > self.params.sz_tier2_limit:
            tier3_span = max(
                0.0, min(taxable_amount, self.params.sz_tier3_limit) - self.params.sz_tier2_limit
            )
            tax += tier3_span * self.params.sz_rate_tier3

        if taxable_amount > self.params.sz_tier3_limit:
            excess = taxable_amount - self.params.sz_tier3_limit
            base_tax, _ = self.calculate_annual_tariff_tax(running_base)
            top_tax, _ = self.calculate_annual_tariff_tax(running_base + excess)
            tax += max(0.0, top_tax - base_tax)

        return tax

    def calculate_sonderzahlungen(
        self,
        input_data: SalaryInput,
        monthly: MonthlyPayrollResult,
        jahressechstel_override: float | None = None,
        sz13_override: float | None = None,
        sz14_override: float | None = None,
        extra_bonus_override: float | None = None,
        bezuege67_abs3_bis8_override: float | None = None,
    ) -> SonderzahlungenSummary:
        """Calculates 13th salary (UZ), 14th salary (WR), optional extra bonus, and § 67 (3-8) payments."""
        sz13_gross = round_cents(
            max(0.0, sz13_override if sz13_override is not None else input_data.effective_uz_brutto)
        )
        sz14_gross = round_cents(
            max(0.0, sz14_override if sz14_override is not None else input_data.effective_wr_brutto)
        )
        bonus_gross = round_cents(
            max(0.0, extra_bonus_override if extra_bonus_override is not None else input_data.extra_bonus_brutto)
        )
        b67_38_brutto = round_cents(
            max(
                0.0,
                bezuege67_abs3_bis8_override
                if bezuege67_abs3_bis8_override is not None
                else input_data.bezuege67_abs3_bis8_jahr,
            )
        )

        default_j6 = 2.0 * (
            monthly.resultierender_endbetrag_brutto + monthly.zulagen68_manuell + monthly.sachbezug
        )
        jahressechstel = round_cents(
            max(0.0, jahressechstel_override if jahressechstel_override is not None else default_j6)
        )

        remaining_j6 = jahressechstel
        remaining_hbg = self.params.hbg_sonderzahlung_jahr
        cumulative_taxable_within_j6 = 0.0
        cumulative_running_tax_base = monthly.tax_base_annual

        def process_item(label: str, gross: float) -> _RawSZItem:
            nonlocal remaining_j6, remaining_hbg, cumulative_taxable_within_j6, cumulative_running_tax_base

            if gross <= 0.0:
                return _RawSZItem(
                    label=label,
                    gross=0.0,
                    within_j6=0.0,
                    ueberhang=0.0,
                    sv=SVBreakdown.zero(),
                    taxable_within_j6=0.0,
                    tax_beguenstigt_raw=0.0,
                    tax_ueberhang=0.0,
                )

            within_j6 = round_cents(min(gross, remaining_j6))
            ueberhang = round_cents(max(0.0, gross - within_j6))
            remaining_j6 = round_cents(max(0.0, remaining_j6 - within_j6))

            sv, next_hbg = self.calculate_sv_sonderzahlung(
                gross=gross,
                is_geringfuegig=monthly.sv.is_geringfuegig,
                remaining_annual_hbg=remaining_hbg,
            )
            remaining_hbg = next_hbg

            sv_within_j6 = round_cents(sv.total * (within_j6 / gross)) if gross > 0.0 else 0.0
            sv_ueberhang = round_cents(max(0.0, sv.total - sv_within_j6))

            taxable_within_j6 = round_cents(max(0.0, within_j6 - sv_within_j6))
            taxable_ueberhang = round_cents(max(0.0, ueberhang - sv_ueberhang))

            prev_base = cumulative_taxable_within_j6
            next_base = prev_base + taxable_within_j6
            cumulative_taxable_within_j6 = next_base

            tax_beguenstigt_raw = round_cents(
                max(
                    0.0,
                    self._cumulative_sz_tax(next_base, monthly.tax_base_annual)
                    - self._cumulative_sz_tax(prev_base, monthly.tax_base_annual),
                )
            )

            tax_ueberhang = 0.0
            if taxable_ueberhang > 0.0:
                tax_before, _ = self.calculate_annual_tariff_tax(cumulative_running_tax_base)
                tax_after, _ = self.calculate_annual_tariff_tax(
                    cumulative_running_tax_base + taxable_ueberhang
                )
                cumulative_running_tax_base += taxable_ueberhang
                tax_ueberhang = round_cents(max(0.0, tax_after - tax_before))

            return _RawSZItem(
                label=label,
                gross=gross,
                within_j6=within_j6,
                ueberhang=ueberhang,
                sv=sv,
                taxable_within_j6=taxable_within_j6,
                tax_beguenstigt_raw=tax_beguenstigt_raw,
                tax_ueberhang=tax_ueberhang,
            )

        raw_items = [
            process_item("13. Gehalt (Urlaubszuschuss)", sz13_gross),
            process_item("14. Gehalt (Weihnachtsremuneration)", sz14_gross),
        ]
        if bonus_gross > 0.0:
            raw_items.append(process_item("Prämie / Bonus", bonus_gross))

        raw_beguenstigt_sum = sum(item.tax_beguenstigt_raw for item in raw_items)
        adjusted_beguenstigt_taxes = [item.tax_beguenstigt_raw for item in raw_items]
        freigrenze_applied = False
        einschleif_applied = False

        if jahressechstel <= self.params.sz_freigrenze:
            freigrenze_applied = any(item.gross > 0.0 for item in raw_items)
            adjusted_beguenstigt_taxes = [0.0 for _ in raw_items]
        elif jahressechstel <= self.params.sz_einschleif_max_j6 and raw_beguenstigt_sum > 0.0:
            max_allowed_tax = round_cents(
                max(
                    0.0,
                    (cumulative_taxable_within_j6 - self.params.sz_einschleif_sockel)
                    * self.params.sz_einschleif_rate,
                )
            )
            if max_allowed_tax < raw_beguenstigt_sum:
                einschleif_applied = True
                scale = max_allowed_tax / raw_beguenstigt_sum
                distributed = 0.0
                last_non_zero_index: int | None = None
                for idx, item in enumerate(raw_items):
                    if item.tax_beguenstigt_raw > 0.0:
                        last_non_zero_index = idx
                for idx, item in enumerate(raw_items):
                    if idx == last_non_zero_index:
                        adjusted_beguenstigt_taxes[idx] = round_cents(
                            max(0.0, max_allowed_tax - distributed)
                        )
                    else:
                        part = round_cents(item.tax_beguenstigt_raw * scale)
                        adjusted_beguenstigt_taxes[idx] = part
                        distributed += part

        def finalize(idx: int) -> SonderzahlungItemResult:
            item = raw_items[idx]
            lst_beguenstigt = adjusted_beguenstigt_taxes[idx]
            lst_total = round_cents(lst_beguenstigt + item.tax_ueberhang)
            netto = round_cents(item.gross - item.sv.total - lst_total)
            return SonderzahlungItemResult(
                label=item.label,
                gross=item.gross,
                within_jahressechstel=item.within_j6,
                sechstelueberhang=item.ueberhang,
                sv=item.sv,
                lohnsteuer_beguenstigt=lst_beguenstigt,
                lohnsteuer_ueberhang=item.tax_ueberhang,
                lohnsteuer_total=lst_total,
                netto=netto,
            )

        uz_result = finalize(0)
        wr_result = finalize(1)
        bonus_result = finalize(2) if len(raw_items) > 2 else None

        b67_38_lst = round_cents(b67_38_brutto * self.params.paragraph67_abs3_bis8_default_tax_rate)
        b67_38_netto = round_cents(b67_38_brutto - b67_38_lst)

        all_results = [uz_result, wr_result] + ([bonus_result] if bonus_result is not None else [])
        total_gross = round_cents(sum(r.gross for r in all_results) + b67_38_brutto)
        total_sv = round_cents(sum(r.sv.total for r in all_results))
        total_lst = round_cents(sum(r.lohnsteuer_total for r in all_results) + b67_38_lst)
        total_netto = round_cents(sum(r.netto for r in all_results) + b67_38_netto)
        total_ueberhang = round_cents(sum(r.sechstelueberhang for r in all_results))
        hbg_used = round_cents(self.params.hbg_sonderzahlung_jahr - remaining_hbg)

        return SonderzahlungenSummary(
            jahressechstel=jahressechstel,
            freigrenze_applied=freigrenze_applied,
            einschleifregelung_applied=einschleif_applied,
            urlaubszuschuss=uz_result,
            weihnachtsremuneration=wr_result,
            extra_bonus=bonus_result,
            bezuege67_abs3_bis8_brutto=b67_38_brutto,
            bezuege67_abs3_bis8_lst=b67_38_lst,
            bezuege67_abs3_bis8_netto=b67_38_netto,
            total_gross=total_gross,
            total_sv=total_sv,
            total_lohnsteuer=total_lst,
            total_netto=total_netto,
            total_sechstelueberhang=total_ueberhang,
            sz_hbg_used=hbg_used,
            sz_hbg_limit=self.params.hbg_sonderzahlung_jahr,
        )

    # MARK: - Annual Payroll

    def calculate_annual_payroll(self, input_data: SalaryInput) -> AnnualPayrollResult:
        """Calculates full 12-month ongoing payroll plus 13th/14th/bonus and L16 totals."""
        monthly_breakdown = [
            self.calculate_monthly_payroll(input_data.input_for_month(m)) for m in range(1, 13)
        ]
        first_month = monthly_breakdown[0]
        has_adjustments = len(input_data.gehaltsanpassungen) > 0

        if not has_adjustments:
            sz = self.calculate_sonderzahlungen(input_data=input_data, monthly=first_month)

            annual_gross_cash = round_cents(first_month.gross_cash * 12.0 + sz.total_gross)
            annual_sv = round_cents(first_month.sv.total * 12.0 + sz.total_sv)
            annual_lst_withheld_monthly = round_cents(first_month.lohnsteuer * 12.0)
            annual_lst = round_cents(annual_lst_withheld_monthly + sz.total_lohnsteuer)
            annual_netto = round_cents(first_month.netto * 12.0 + sz.total_netto)

            avg12 = round_cents(annual_netto / 12.0)
            avg14 = round_cents(annual_netto / 14.0)

            bvk_monthly_base = (
                first_month.resultierender_endbetrag_brutto
                + first_month.zulagen68_manuell
                + (first_month.steuerfrei3_und124 if input_data.steuerfrei3_und124_sv_pflichtig else 0.0)
                + first_month.sachbezug
            )
            bvk_annual_base = bvk_monthly_base * 12.0 + (sz.total_gross - sz.bezuege67_abs3_bis8_brutto)
            bvk_employer = round_cents(bvk_annual_base * self.params.bvk_rate)

            lohnzettel_jahr = LohnzettelBreakdown(
                bezuege_ohne26_entgelt=round_cents(first_month.bezuege_ohne26_entgelt * 12.0),
                zulagen_zuschlaege68=round_cents(first_month.zulagen68_steuerfrei_gesamt * 12.0),
                steuerfrei26=round_cents(first_month.steuerfrei26 * 12.0),
                steuerfrei3_und124=round_cents(first_month.steuerfrei3_und124 * 12.0),
                sv_beitrag_laufend=round_cents(first_month.sv.total * 12.0),
                lst_beitrag_laufend=annual_lst_withheld_monthly,
                bezuege67_abs1_und2=round_cents(
                    sz.total_gross - sz.bezuege67_abs3_bis8_brutto - sz.total_sechstelueberhang
                ),
                jahressechstel=sz.jahressechstel,
                ueberhang67_abs1_und2=sz.total_sechstelueberhang,
                bezuege67_abs3_bis8=sz.bezuege67_abs3_bis8_brutto,
                sv_beitrag_sz=sz.total_sv,
                lst_beitrag_sz=sz.total_lohnsteuer,
                endbetrag_netto=annual_netto,
            )

            return AnnualPayrollResult(
                params=self.params,
                monthly=first_month,
                monthly_breakdown=monthly_breakdown,
                has_mid_year_adjustments=False,
                sonderzahlungen=sz,
                annual_gross_cash=annual_gross_cash,
                annual_sv=annual_sv,
                annual_lohnsteuer=annual_lst,
                annual_lst_withheld_monthly=annual_lst_withheld_monthly,
                annual_lst_actual_tariff=annual_lst_withheld_monthly,
                estimated_anv_refund=0.0,
                annual_netto=annual_netto,
                average_monthly_netto12=avg12,
                average_monthly_netto14=avg14,
                bvk_annual_employer=bvk_employer,
                lohnzettel_jahr=lohnzettel_jahr,
            )

        # Mid-year salary adjustments active: compute true annual Kontrollsechstel & ANV reconciliation
        annual_sechstel_base = sum(
            m.resultierender_endbetrag_brutto + m.zulagen68_manuell + m.sachbezug
            for m in monthly_breakdown
        )
        true_j6 = round_cents(annual_sechstel_base / 6.0)

        if input_data.sz_bemessungs_modus == SZBemessungsModus.FAELLIGKEITSPRINZIP:
            uz_month = min(12, max(1, input_data.uz_payout_month))
            wr_month = min(12, max(1, input_data.wr_payout_month))
            uz_gross = (
                input_data.custom_uz_brutto
                if input_data.custom_uz_brutto is not None
                else input_data.input_for_month(uz_month).effective_uz_brutto
            )
            wr_gross = (
                input_data.custom_wr_brutto
                if input_data.custom_wr_brutto is not None
                else input_data.input_for_month(wr_month).effective_wr_brutto
            )
        else:
            avg_uz = round_cents(
                sum(input_data.input_for_month(m).effective_uz_brutto for m in range(1, 13)) / 12.0
            )
            avg_wr = round_cents(
                sum(input_data.input_for_month(m).effective_wr_brutto for m in range(1, 13)) / 12.0
            )
            uz_gross = input_data.custom_uz_brutto if input_data.custom_uz_brutto is not None else avg_uz
            wr_gross = input_data.custom_wr_brutto if input_data.custom_wr_brutto is not None else avg_wr

        sum_monthly_tax_base = sum(m.tax_base_monthly for m in monthly_breakdown)
        actual_annual_tax_base = max(
            0.0, round_cents(sum_monthly_tax_base - self.params.werbungskostenpauschale_jahr)
        )
        actual_tariff_tax, actual_marginal_rate = self.calculate_annual_tariff_tax(actual_annual_tax_base)
        annual_credits = self.calculate_annual_credits(input_data)
        annual_lst_actual = round_cents(max(0.0, actual_tariff_tax - annual_credits))
        sum_monthly_lst = round_cents(sum(m.lohnsteuer for m in monthly_breakdown))
        estimated_anv_refund = round_cents(max(0.0, sum_monthly_lst - annual_lst_actual))

        last_month = monthly_breakdown[11]
        all_geringfuegig = all(m.sv.is_geringfuegig for m in monthly_breakdown)
        sv_ref = SVBreakdown(
            beitragsgrundlage=last_month.sv.beitragsgrundlage,
            is_geringfuegig=all_geringfuegig,
            is_capped_at_hbg=last_month.sv.is_capped_at_hbg,
            kv=last_month.sv.kv,
            pv=last_month.sv.pv,
            av=last_month.sv.av,
            av_rate=last_month.sv.av_rate,
            ak=last_month.sv.ak,
            wf=last_month.sv.wf,
            total=last_month.sv.total,
        )
        reference_monthly = MonthlyPayrollResult(
            grundgehalt_brutto=last_month.grundgehalt_brutto,
            uep_oder_all_in_anteil=last_month.uep_oder_all_in_anteil,
            resultierender_endbetrag_brutto=last_month.resultierender_endbetrag_brutto,
            zulagen68_auto_aus_uep=last_month.zulagen68_auto_aus_uep,
            zulagen68_manuell=last_month.zulagen68_manuell,
            zulagen68_steuerfrei_gesamt=last_month.zulagen68_steuerfrei_gesamt,
            steuerfrei26=last_month.steuerfrei26,
            steuerfrei3_und124=last_month.steuerfrei3_und124,
            bezuege_ohne26_entgelt=last_month.bezuege_ohne26_entgelt,
            gross_cash=last_month.gross_cash,
            sachbezug=last_month.sachbezug,
            sv=sv_ref,
            pendlerpauschale_monat=last_month.pendlerpauschale_monat,
            tax_base_monthly=last_month.tax_base_monthly,
            tax_base_annual=actual_annual_tax_base,
            marginal_tax_rate=actual_marginal_rate,
            annual_tariff_tax=actual_tariff_tax,
            annual_credits_total=annual_credits,
            lohnsteuer=last_month.lohnsteuer,
            netto=last_month.netto,
            lohnzettel=last_month.lohnzettel,
        )

        sz = self.calculate_sonderzahlungen(
            input_data=input_data,
            monthly=reference_monthly,
            jahressechstel_override=true_j6,
            sz13_override=uz_gross,
            sz14_override=wr_gross,
        )

        sum_monthly_gross_cash = round_cents(sum(m.gross_cash for m in monthly_breakdown))
        sum_monthly_sv = round_cents(sum(m.sv.total for m in monthly_breakdown))
        sum_monthly_netto = round_cents(sum(m.netto for m in monthly_breakdown))

        annual_gross_cash = round_cents(sum_monthly_gross_cash + sz.total_gross)
        annual_sv = round_cents(sum_monthly_sv + sz.total_sv)
        annual_lst = round_cents(sum_monthly_lst + sz.total_lohnsteuer)
        annual_netto = round_cents(sum_monthly_netto + sz.total_netto)

        avg12 = round_cents(annual_netto / 12.0)
        avg14 = round_cents(annual_netto / 14.0)

        bvk_monthly_sum = sum(
            m.resultierender_endbetrag_brutto
            + m.zulagen68_manuell
            + (m.steuerfrei3_und124 if input_data.steuerfrei3_und124_sv_pflichtig else 0.0)
            + m.sachbezug
            for m in monthly_breakdown
        )
        bvk_annual_base = bvk_monthly_sum + (sz.total_gross - sz.bezuege67_abs3_bis8_brutto)
        bvk_employer = round_cents(bvk_annual_base * self.params.bvk_rate)

        lohnzettel_jahr = LohnzettelBreakdown(
            bezuege_ohne26_entgelt=round_cents(sum(m.bezuege_ohne26_entgelt for m in monthly_breakdown)),
            zulagen_zuschlaege68=round_cents(
                sum(m.zulagen68_steuerfrei_gesamt for m in monthly_breakdown)
            ),
            steuerfrei26=round_cents(sum(m.steuerfrei26 for m in monthly_breakdown)),
            steuerfrei3_und124=round_cents(sum(m.steuerfrei3_und124 for m in monthly_breakdown)),
            sv_beitrag_laufend=sum_monthly_sv,
            lst_beitrag_laufend=sum_monthly_lst,
            bezuege67_abs1_und2=round_cents(
                sz.total_gross - sz.bezuege67_abs3_bis8_brutto - sz.total_sechstelueberhang
            ),
            jahressechstel=sz.jahressechstel,
            ueberhang67_abs1_und2=sz.total_sechstelueberhang,
            bezuege67_abs3_bis8=sz.bezuege67_abs3_bis8_brutto,
            sv_beitrag_sz=sz.total_sv,
            lst_beitrag_sz=sz.total_lohnsteuer,
            endbetrag_netto=annual_netto,
        )

        return AnnualPayrollResult(
            params=self.params,
            monthly=first_month,
            monthly_breakdown=monthly_breakdown,
            has_mid_year_adjustments=True,
            sonderzahlungen=sz,
            annual_gross_cash=annual_gross_cash,
            annual_sv=annual_sv,
            annual_lohnsteuer=annual_lst,
            annual_lst_withheld_monthly=sum_monthly_lst,
            annual_lst_actual_tariff=annual_lst_actual,
            estimated_anv_refund=estimated_anv_refund,
            annual_netto=annual_netto,
            average_monthly_netto12=avg12,
            average_monthly_netto14=avg14,
            bvk_annual_employer=bvk_employer,
            lohnzettel_jahr=lohnzettel_jahr,
        )

    # MARK: - Kündigung zum Stichtag (Endabrechnung)

    def calculate_termination(
        self,
        salary_input: SalaryInput,
        termination_input: TerminationInput,
    ) -> TerminationResult:
        """Calculates full termination settlement (Kündigung zum Stichtag)."""
        entry_day = termination_input.eintrittsdatum
        exit_day = termination_input.stichtag
        exit_year = exit_day.year

        jan1 = date(exit_year, 1, 1)
        dec31 = date(exit_year, 12, 31)
        days_in_year = _days_inclusive(jan1, dec31)

        if exit_day < entry_day:
            return TerminationResult(
                is_valid_date_range=False,
                year=exit_year,
                days_in_year=days_in_year,
                days_employed_in_year=0,
                aliquot_factor=0.0,
                exit_month_worked_days=0,
                exit_month_total_days=30,
                exit_month_gross=0.0,
                exit_month_sv_breakdown=SVBreakdown.zero(),
                exit_month_sv=0.0,
                exit_month_marginal_tax_rate=0.0,
                exit_month_lst=0.0,
                exit_month_netto=0.0,
                uz_anspruch_brutto=0.0,
                uz_claim_sv=0.0,
                uz_claim_lst=0.0,
                uz_anspruch_netto=0.0,
                uz_bereits_erhalten_brutto=termination_input.already_paid_uz_brutto,
                uz_paid_netto=0.0,
                uz_differenz_brutto=0.0,
                wr_anspruch_brutto=0.0,
                wr_claim_sv=0.0,
                wr_claim_lst=0.0,
                wr_anspruch_netto=0.0,
                wr_bereits_erhalten_brutto=termination_input.already_paid_wr_brutto,
                wr_paid_netto=0.0,
                wr_differenz_brutto=0.0,
                sz_differenz_gesamt_brutto=0.0,
                sz_claim_netto_total=0.0,
                sz_paid_netto_total=0.0,
                sz_claim_sv_total=0.0,
                sz_paid_sv_total=0.0,
                sz_diff_kv=0.0,
                sz_diff_pv=0.0,
                sz_diff_av=0.0,
                sz_differenz_sv=0.0,
                sz_claim_lst_beguenstigt=0.0,
                sz_claim_lst_ueberhang=0.0,
                sz_paid_lst_total=0.0,
                sz_diff_lst_beguenstigt=0.0,
                sz_diff_lst_ueberhang=0.0,
                sz_differenz_lst=0.0,
                sz_differenz_netto=0.0,
                ytd_laufend_brutto=0.0,
                kontrollsechstel=0.0,
                kontrollsechstel_ueberhang=0.0,
                uel=None,
                endabrechnung_brutto=0.0,
                endabrechnung_sv=0.0,
                endabrechnung_lst=0.0,
                endabrechnung_netto=0.0,
                lohnzettel_endabrechnung=LohnzettelBreakdown.zero(),
                hinweise=["Das Austrittsdatum (Stichtag) liegt vor dem Eintrittsdatum."],
            )

        effective_start_in_year = max(jan1, entry_day)
        days_employed_in_year = _days_inclusive(effective_start_in_year, exit_day)

        exit_month = exit_day.month
        exit_month_start = date(exit_year, exit_month, 1)
        exit_month_total_days = _days_in_month(exit_year, exit_month)
        first_worked_in_exit_month = max(exit_month_start, entry_day)
        exit_month_worked_days = _days_inclusive(first_worked_in_exit_month, exit_day)
        is_full_exit_month = exit_month_worked_days == exit_month_total_days
        exit_month_factor = (
            1.0 if is_full_exit_month else (float(exit_month_worked_days) / float(exit_month_total_days))
        )

        exit_month_input = salary_input.input_for_month(exit_month)
        full_monthly = self.calculate_monthly_payroll(exit_month_input)

        if is_full_exit_month:
            exit_month_gross = full_monthly.gross_cash
            exit_month_sv_breakdown = full_monthly.sv
            exit_month_sv = full_monthly.sv.total
            exit_month_lst = full_monthly.lohnsteuer
            exit_month_netto = full_monthly.netto
        else:
            exit_month_gross = round_cents(full_monthly.gross_cash * exit_month_factor)
            sv_base_cash_full = (
                full_monthly.resultierender_endbetrag_brutto
                + full_monthly.zulagen68_manuell
                + (
                    full_monthly.steuerfrei3_und124
                    if exit_month_input.steuerfrei3_und124_sv_pflichtig
                    else 0.0
                )
            )
            prorated_sv_cash = round_cents(sv_base_cash_full * exit_month_factor)
            prorated_sachbezug = round_cents(full_monthly.sachbezug * exit_month_factor)
            daily_cap = min(
                self.params.hbg_laufend_monat,
                self.params.hbg_laufend_tag * float(exit_month_worked_days),
            )
            sv = self.calculate_sv_laufend(
                gross_cash=prorated_sv_cash,
                sachbezug=prorated_sachbezug,
                bundesland=exit_month_input.bundesland,
                hbg_cap_override=daily_cap,
                geringfuegig_override=full_monthly.sv.is_geringfuegig,
            )
            exit_month_sv_breakdown = sv
            exit_month_sv = sv.total
            exit_month_lst = round_cents(full_monthly.lohnsteuer * exit_month_factor)
            exit_month_netto = round_cents(exit_month_gross - exit_month_sv - exit_month_lst)

        if termination_input.aliquotierung_basis == AliquotierungBasis.KALENDERTAGE:
            aliquot_factor = float(days_employed_in_year) / float(days_in_year)
        else:
            start_month = effective_start_in_year.month
            months = float(max(0, exit_month - start_month))
            months += float(exit_month_worked_days) / float(exit_month_total_days)
            aliquot_factor = min(1.0, months / 12.0)

        loses_sz = (
            termination_input.kuendigungsart == Kuendigungsart.BEGRUENDETE_ENTLASSUNG
            and termination_input.sz_verlust_bei_entlassung
        )
        if (
            not salary_input.gehaltsanpassungen
            or salary_input.sz_bemessungs_modus == SZBemessungsModus.FAELLIGKEITSPRINZIP
        ):
            uz_reference_brutto = exit_month_input.effective_uz_brutto
            wr_reference_brutto = exit_month_input.effective_wr_brutto
        else:
            weighted_uz, weighted_wr = self._compute_weighted_sz_reference(
                salary_input=salary_input,
                start_in_year=effective_start_in_year,
                exit_day=exit_day,
            )
            uz_reference_brutto = (
                salary_input.custom_uz_brutto
                if salary_input.custom_uz_brutto is not None
                else weighted_uz
            )
            wr_reference_brutto = (
                salary_input.custom_wr_brutto
                if salary_input.custom_wr_brutto is not None
                else weighted_wr
            )

        uz_anspruch = 0.0 if loses_sz else round_cents(uz_reference_brutto * aliquot_factor)
        wr_anspruch = 0.0 if loses_sz else round_cents(wr_reference_brutto * aliquot_factor)

        paid_uz = round_cents(max(0.0, termination_input.already_paid_uz_brutto))
        paid_wr = round_cents(max(0.0, termination_input.already_paid_wr_brutto))

        uz_diff = round_cents(uz_anspruch - paid_uz)
        wr_diff = round_cents(wr_anspruch - paid_wr)
        sz_diff_brutto = round_cents(uz_diff + wr_diff)

        ytd_laufend_brutto = round_cents(
            self._compute_ytd_laufend_gross(
                salary_input=salary_input,
                start_in_year=effective_start_in_year,
                exit_day=exit_day,
            )
        )
        kontrollsechstel = round_cents(ytd_laufend_brutto / 6.0)

        claim_sz_summary = self.calculate_sonderzahlungen(
            input_data=exit_month_input,
            monthly=full_monthly,
            jahressechstel_override=kontrollsechstel,
            sz13_override=uz_anspruch,
            sz14_override=wr_anspruch,
            extra_bonus_override=0.0,
            bezuege67_abs3_bis8_override=0.0,
        )
        paid_sz_summary = self.calculate_sonderzahlungen(
            input_data=exit_month_input,
            monthly=full_monthly,
            jahressechstel_override=kontrollsechstel,
            sz13_override=paid_uz,
            sz14_override=paid_wr,
            extra_bonus_override=0.0,
            bezuege67_abs3_bis8_override=0.0,
        )

        sz_diff_sv = round_cents(claim_sz_summary.total_sv - paid_sz_summary.total_sv)
        sz_diff_lst = round_cents(claim_sz_summary.total_lohnsteuer - paid_sz_summary.total_lohnsteuer)
        sz_diff_netto = round_cents(sz_diff_brutto - sz_diff_sv - sz_diff_lst)
        kontrollsechstel_ueberhang = claim_sz_summary.total_sechstelueberhang

        sz_claim_kv = claim_sz_summary.urlaubszuschuss.sv.kv + claim_sz_summary.weihnachtsremuneration.sv.kv
        sz_claim_pv = claim_sz_summary.urlaubszuschuss.sv.pv + claim_sz_summary.weihnachtsremuneration.sv.pv
        sz_claim_av = claim_sz_summary.urlaubszuschuss.sv.av + claim_sz_summary.weihnachtsremuneration.sv.av
        sz_paid_kv = paid_sz_summary.urlaubszuschuss.sv.kv + paid_sz_summary.weihnachtsremuneration.sv.kv
        sz_paid_pv = paid_sz_summary.urlaubszuschuss.sv.pv + paid_sz_summary.weihnachtsremuneration.sv.pv
        sz_paid_av = paid_sz_summary.urlaubszuschuss.sv.av + paid_sz_summary.weihnachtsremuneration.sv.av
        sz_diff_kv = round_cents(sz_claim_kv - sz_paid_kv)
        sz_diff_pv = round_cents(sz_claim_pv - sz_paid_pv)
        sz_diff_av = round_cents(sz_claim_av - sz_paid_av)

        sz_claim_lst_beg = round_cents(
            claim_sz_summary.urlaubszuschuss.lohnsteuer_beguenstigt
            + claim_sz_summary.weihnachtsremuneration.lohnsteuer_beguenstigt
        )
        sz_claim_lst_ueb = round_cents(
            claim_sz_summary.urlaubszuschuss.lohnsteuer_ueberhang
            + claim_sz_summary.weihnachtsremuneration.lohnsteuer_ueberhang
        )
        sz_paid_lst_beg = round_cents(
            paid_sz_summary.urlaubszuschuss.lohnsteuer_beguenstigt
            + paid_sz_summary.weihnachtsremuneration.lohnsteuer_beguenstigt
        )
        sz_paid_lst_ueb = round_cents(
            paid_sz_summary.urlaubszuschuss.lohnsteuer_ueberhang
            + paid_sz_summary.weihnachtsremuneration.lohnsteuer_ueberhang
        )
        sz_diff_lst_beg = round_cents(sz_claim_lst_beg - sz_paid_lst_beg)
        sz_diff_lst_ueb = round_cents(sz_claim_lst_ueb - sz_paid_lst_ueb)

        uel_result: UrlaubsersatzleistungResult | None = None
        if termination_input.include_urlaubsersatzleistung:
            vac_start = self._vacation_year_start(
                eintrittsdatum=entry_day,
                stichtag=exit_day,
                modus=termination_input.urlaubsjahr_modus,
            )
            vac_year_end = _add_one_year_minus_one_day(vac_start)
            days_in_vac_year = _days_inclusive(vac_start, vac_year_end)
            worked_days_in_vac_year = max(0, _days_inclusive(vac_start, exit_day))

            annual_vacation_days = termination_input.urlaubsmodell.annual_days
            aliquote_tage = round_cents(
                annual_vacation_days * float(worked_days_in_vac_year) / float(days_in_vac_year)
            )
            consumed = max(0.0, termination_input.konsumierte_urlaubstage)
            offene_tage_laufend = round_cents(max(0.0, aliquote_tage - consumed))
            alturlaub = round_cents(max(0.0, termination_input.alturlaub_tage))
            gesamt_offene_tage = round_cents(offene_tage_laufend + alturlaub)

            divisor = termination_input.urlaubsmodell.divisor
            laufend_tagessatz = full_monthly.resultierender_endbetrag_brutto / divisor
            sz_tagessatz = (
                (exit_month_input.effective_uz_brutto + exit_month_input.effective_wr_brutto) / 12.0
            ) / divisor

            uel_laufend_brutto = round_cents(gesamt_offene_tage * laufend_tagessatz)
            uel_sz_brutto = round_cents(gesamt_offene_tage * sz_tagessatz)
            uel_total_brutto = round_cents(uel_laufend_brutto + uel_sz_brutto)

            sv_extension_days = (
                max(
                    1,
                    int(math.floor(gesamt_offene_tage * termination_input.urlaubsmodell.sv_extension_multiplier)),
                )
                if gesamt_offene_tage > 0.0
                else 0
            )
            sv_ende_datum = exit_day + timedelta(days=sv_extension_days)

            uel_sv_laufend = 0.0
            uel_sv_sz = 0.0
            uel_sv = 0.0
            uel_lst_laufend = 0.0
            uel_lst_sz_beg = 0.0
            uel_lst_sz_ueb = 0.0
            uel_lst = 0.0

            if uel_total_brutto > 0.0:
                laufend_hbg_cap = self.params.hbg_laufend_tag * float(max(1, sv_extension_days))
                sv_laufend = self.calculate_sv_laufend(
                    gross_cash=uel_laufend_brutto,
                    sachbezug=0.0,
                    bundesland=salary_input.bundesland,
                    hbg_cap_override=laufend_hbg_cap,
                    geringfuegig_override=full_monthly.sv.is_geringfuegig,
                )

                remaining_sz_hbg = max(0.0, self.params.hbg_sonderzahlung_jahr - claim_sz_summary.sz_hbg_used)
                sv_sz, _ = self.calculate_sv_sonderzahlung(
                    gross=uel_sz_brutto,
                    is_geringfuegig=full_monthly.sv.is_geringfuegig,
                    remaining_annual_hbg=remaining_sz_hbg,
                )
                uel_sv_laufend = sv_laufend.total
                uel_sv_sz = sv_sz.total
                uel_sv = round_cents(uel_sv_laufend + uel_sv_sz)

                taxable_uel_laufend = max(0.0, uel_laufend_brutto - sv_laufend.total)
                tax_before, _ = self.calculate_annual_tariff_tax(full_monthly.tax_base_annual)
                tax_after, _ = self.calculate_annual_tariff_tax(
                    full_monthly.tax_base_annual + taxable_uel_laufend
                )
                uel_lst_laufend = round_cents(max(0.0, tax_after - tax_before))

                taxable_uel_sz = max(0.0, uel_sz_brutto - sv_sz.total)
                remaining_j6_for_uel = max(0.0, kontrollsechstel - (uz_anspruch + wr_anspruch))
                within_j6_sz = min(uel_sz_brutto, remaining_j6_for_uel)
                ratio_within = (within_j6_sz / uel_sz_brutto) if uel_sz_brutto > 0.0 else 0.0
                uel_lst_sz_beg = round_cents(taxable_uel_sz * ratio_within * self.params.sz_rate_tier1)
                ueberhang_uel_sz = taxable_uel_sz * (1.0 - ratio_within)
                tax_before_u, _ = self.calculate_annual_tariff_tax(
                    full_monthly.tax_base_annual + taxable_uel_laufend
                )
                tax_after_u, _ = self.calculate_annual_tariff_tax(
                    full_monthly.tax_base_annual + taxable_uel_laufend + ueberhang_uel_sz
                )
                uel_lst_sz_ueb = round_cents(max(0.0, tax_after_u - tax_before_u))

                uel_lst = round_cents(uel_lst_laufend + uel_lst_sz_beg + uel_lst_sz_ueb)

            uel_netto = round_cents(uel_total_brutto - uel_sv - uel_lst)
            uel_result = UrlaubsersatzleistungResult(
                aliquote_tage_laufendes_jahr=aliquote_tage,
                offene_tage_laufendes_jahr=offene_tage_laufend,
                alturlaub_tage=alturlaub,
                gesamt_offene_tage=gesamt_offene_tage,
                laufend_brutto=uel_laufend_brutto,
                sz_anteil_brutto=uel_sz_brutto,
                total_brutto=uel_total_brutto,
                sv_laufend=uel_sv_laufend,
                sv_sz=uel_sv_sz,
                sv_total=uel_sv,
                lst_laufend=uel_lst_laufend,
                lst_sz_beguenstigt=uel_lst_sz_beg,
                lst_sz_ueberhang=uel_lst_sz_ueb,
                lohnsteuer_total=uel_lst,
                netto_total=uel_netto,
                sv_verlaengerung_kalendertage=sv_extension_days,
                sv_ende_datum=sv_ende_datum,
            )

        uel_brutto = uel_result.total_brutto if uel_result is not None else 0.0
        uel_sv_val = uel_result.sv_total if uel_result is not None else 0.0
        uel_lst_val = uel_result.lohnsteuer_total if uel_result is not None else 0.0
        uel_netto_val = uel_result.netto_total if uel_result is not None else 0.0

        end_brutto = round_cents(exit_month_gross + sz_diff_brutto + uel_brutto)
        end_sv = round_cents(exit_month_sv + sz_diff_sv + uel_sv_val)
        end_lst = round_cents(exit_month_lst + sz_diff_lst + uel_lst_val)
        end_netto = round_cents(exit_month_netto + sz_diff_netto + uel_netto_val)

        bezuege67_abs1_und2_end = (
            round_cents(max(0.0, sz_diff_brutto - kontrollsechstel_ueberhang))
            if sz_diff_brutto >= 0.0
            else sz_diff_brutto
        )

        lohnzettel_endabrechnung = LohnzettelBreakdown(
            bezuege_ohne26_entgelt=round_cents(full_monthly.bezuege_ohne26_entgelt * exit_month_factor),
            zulagen_zuschlaege68=round_cents(full_monthly.zulagen68_steuerfrei_gesamt * exit_month_factor),
            steuerfrei26=round_cents(full_monthly.steuerfrei26 * exit_month_factor),
            steuerfrei3_und124=round_cents(full_monthly.steuerfrei3_und124 * exit_month_factor),
            sv_beitrag_laufend=exit_month_sv,
            lst_beitrag_laufend=exit_month_lst,
            bezuege67_abs1_und2=bezuege67_abs1_und2_end,
            jahressechstel=kontrollsechstel,
            ueberhang67_abs1_und2=kontrollsechstel_ueberhang,
            bezuege67_abs3_bis8=uel_brutto,
            sv_beitrag_sz=round_cents(sz_diff_sv + uel_sv_val),
            lst_beitrag_sz=round_cents(sz_diff_lst + uel_lst_val),
            endbetrag_netto=end_netto,
        )

        hinweise: list[str] = [termination_input.kuendigungsart.hinweis_text]
        if salary_input.gehaltsanpassungen:
            hinweise.append(
                f"Unterjährige Gehaltsanpassungen wurden bei Austrittsmonat, YTD-Kontrollsechstel und "
                f"anteiligen Sonderzahlungen ({salary_input.sz_bemessungs_modus.display_name}) berücksichtigt."
            )
        if sz_diff_brutto < 0.0:
            hinweise.append(
                "Achtung Rückverrechnung: Es wurden bereits mehr Sonderzahlungen ausbezahlt, als bis zum "
                "Stichtag aliquot zustehen. Je nach Kollektivvertrag kann eine Rückforderung (insb. bei "
                "Dienstgeberkündigung) ausgeschlossen sein."
            )
        if kontrollsechstel_ueberhang > 0.0:
            hinweise.append(
                "Kontrollsechstel-Überhang: Durch die unterjährige Beendigung übersteigen die zustehenden "
                "Sonderzahlungen 1/6 der Jahresbezüge (§ 77 Abs. 4a EStG) – der Überhang wird zum Tarif "
                "nachversteuert (entfällt ggf. bei anschließendem Jobwechsel)."
            )
        if uel_result is not None and uel_result.sv_verlaengerung_kalendertage > 0:
            hinweise.append(
                f"Sozialversicherungs-Verlängerung: Die Urlaubsersatzleistung verlängert die "
                f"Pflichtversicherung um {uel_result.sv_verlaengerung_kalendertage} Kalendertage "
                f"(wichtig für Arbeitslosengeld / nahtlose Versicherung)."
            )

        return TerminationResult(
            is_valid_date_range=True,
            year=exit_year,
            days_in_year=days_in_year,
            days_employed_in_year=days_employed_in_year,
            aliquot_factor=aliquot_factor,
            exit_month_worked_days=exit_month_worked_days,
            exit_month_total_days=exit_month_total_days,
            exit_month_gross=exit_month_gross,
            exit_month_sv_breakdown=exit_month_sv_breakdown,
            exit_month_sv=exit_month_sv,
            exit_month_marginal_tax_rate=full_monthly.marginal_tax_rate,
            exit_month_lst=exit_month_lst,
            exit_month_netto=exit_month_netto,
            uz_anspruch_brutto=uz_anspruch,
            uz_claim_sv=claim_sz_summary.urlaubszuschuss.sv.total,
            uz_claim_lst=claim_sz_summary.urlaubszuschuss.lohnsteuer_total,
            uz_anspruch_netto=claim_sz_summary.urlaubszuschuss.netto,
            uz_bereits_erhalten_brutto=paid_uz,
            uz_paid_netto=paid_sz_summary.urlaubszuschuss.netto,
            uz_differenz_brutto=uz_diff,
            wr_anspruch_brutto=wr_anspruch,
            wr_claim_sv=claim_sz_summary.weihnachtsremuneration.sv.total,
            wr_claim_lst=claim_sz_summary.weihnachtsremuneration.lohnsteuer_total,
            wr_anspruch_netto=claim_sz_summary.weihnachtsremuneration.netto,
            wr_bereits_erhalten_brutto=paid_wr,
            wr_paid_netto=paid_sz_summary.weihnachtsremuneration.netto,
            wr_differenz_brutto=wr_diff,
            sz_differenz_gesamt_brutto=sz_diff_brutto,
            sz_claim_netto_total=claim_sz_summary.total_netto,
            sz_paid_netto_total=paid_sz_summary.total_netto,
            sz_claim_sv_total=claim_sz_summary.total_sv,
            sz_paid_sv_total=paid_sz_summary.total_sv,
            sz_diff_kv=sz_diff_kv,
            sz_diff_pv=sz_diff_pv,
            sz_diff_av=sz_diff_av,
            sz_differenz_sv=sz_diff_sv,
            sz_claim_lst_beguenstigt=sz_claim_lst_beg,
            sz_claim_lst_ueberhang=sz_claim_lst_ueb,
            sz_paid_lst_total=paid_sz_summary.total_lohnsteuer,
            sz_diff_lst_beguenstigt=sz_diff_lst_beg,
            sz_diff_lst_ueberhang=sz_diff_lst_ueb,
            sz_differenz_lst=sz_diff_lst,
            sz_differenz_netto=sz_diff_netto,
            ytd_laufend_brutto=ytd_laufend_brutto,
            kontrollsechstel=kontrollsechstel,
            kontrollsechstel_ueberhang=kontrollsechstel_ueberhang,
            uel=uel_result,
            endabrechnung_brutto=end_brutto,
            endabrechnung_sv=end_sv,
            endabrechnung_lst=end_lst,
            endabrechnung_netto=end_netto,
            lohnzettel_endabrechnung=lohnzettel_endabrechnung,
            hinweise=hinweise,
        )

    def _compute_ytd_laufend_gross(
        self,
        salary_input: SalaryInput,
        start_in_year: date,
        exit_day: date,
    ) -> float:
        start_month = start_in_year.month
        exit_month = exit_day.month
        year = exit_day.year

        total = 0.0
        for month in range(start_month, exit_month + 1):
            month_start = date(year, month, 1)
            total_days = _days_in_month(year, month)
            month_end = date(year, month, total_days)
            effective_from = max(month_start, start_in_year)
            effective_to = min(month_end, exit_day)
            if effective_to >= effective_from:
                m_monthly = self.calculate_monthly_payroll(salary_input.input_for_month(month))
                sechstel_basis = (
                    m_monthly.resultierender_endbetrag_brutto
                    + m_monthly.zulagen68_manuell
                    + m_monthly.sachbezug
                )
                worked = _days_inclusive(effective_from, effective_to)
                if worked == total_days:
                    total += sechstel_basis
                else:
                    total += sechstel_basis * (float(worked) / float(total_days))
        return total

    def _compute_weighted_sz_reference(
        self,
        salary_input: SalaryInput,
        start_in_year: date,
        exit_day: date,
    ) -> tuple[float, float]:
        start_month = start_in_year.month
        exit_month = exit_day.month
        year = exit_day.year

        total_days = 0
        weighted_uz = 0.0
        weighted_wr = 0.0

        for month in range(start_month, exit_month + 1):
            month_start = date(year, month, 1)
            days_in_month = _days_in_month(year, month)
            month_end = date(year, month, days_in_month)
            effective_from = max(month_start, start_in_year)
            effective_to = min(month_end, exit_day)
            if effective_to >= effective_from:
                worked = _days_inclusive(effective_from, effective_to)
                m_input = salary_input.input_for_month(month)
                total_days += worked
                weighted_uz += m_input.effective_uz_brutto * float(worked)
                weighted_wr += m_input.effective_wr_brutto * float(worked)

        if total_days <= 0:
            return (salary_input.effective_uz_brutto, salary_input.effective_wr_brutto)
        return (weighted_uz / float(total_days), weighted_wr / float(total_days))

    def _vacation_year_start(
        self,
        eintrittsdatum: date,
        stichtag: date,
        modus: UrlaubsjahrModus,
    ) -> date:
        exit_year = stichtag.year
        if modus == UrlaubsjahrModus.KALENDERJAHR:
            return max(eintrittsdatum, date(exit_year, 1, 1))

        entry_month = eintrittsdatum.month
        entry_day = eintrittsdatum.day
        candidate_this_year = _safe_date(exit_year, entry_month, entry_day)
        if candidate_this_year <= stichtag:
            return max(eintrittsdatum, candidate_this_year)
        prev_year = exit_year - 1
        candidate_prev_year = _safe_date(prev_year, entry_month, entry_day)
        return max(eintrittsdatum, candidate_prev_year)

    # MARK: - Monats-Gehaltszettel (inkl. Austrittsdatum & Jahressummen)

    def calculate_monthly_payslip(
        self,
        salary_input: SalaryInput,
        termination_input: TerminationInput,
        year: int,
        month: int,
        consider_termination: bool,
    ) -> MonthlyPayslipResult:
        """Calculates the complete monthly Austrian payslip (Gehaltszettel) for a given calendar month."""
        clamped_month = min(12, max(1, month))
        entry_day = termination_input.eintrittsdatum
        exit_day = termination_input.stichtag
        exit_year = exit_day.year
        exit_month = exit_day.month
        entry_year = entry_day.year
        entry_month = entry_day.month

        termination_applies = consider_termination and (exit_year == year) and (exit_day >= entry_day)

        if termination_applies and clamped_month > exit_month:
            exit_payslip = self.calculate_monthly_payslip(
                salary_input=salary_input,
                termination_input=termination_input,
                year=year,
                month=exit_month,
                consider_termination=True,
            )
            total_days = _days_in_month(year, clamped_month)
            return MonthlyPayslipResult(
                year=year,
                month=clamped_month,
                is_after_termination=True,
                is_termination_month=False,
                termination_date=exit_day,
                worked_days_in_month=0,
                total_days_in_month=total_days,
                gehalt_brutto=0.0,
                uest_pauschale_grundlohn=0.0,
                uest_pauschale_zuschlag_frei=0.0,
                uest_pauschale_zuschlag_pflichtig=0.0,
                all_in_ueberzahlung=0.0,
                zulagen68_manuell=0.0,
                steuerfrei26=0.0,
                steuerfrei3_und124=0.0,
                urlaubszuschuss=0.0,
                weihnachtsremuneration=0.0,
                extra_bonus=0.0,
                urlaubsersatzleistung=0.0,
                summe_brutto=0.0,
                sv_beitrag_laufend=0.0,
                sv_beitrag_sz=0.0,
                sv_beitrag_sz_vormonate=0.0,
                lst_beitrag_laufend=0.0,
                lst_beitrag_sz=0.0,
                lst_beitrag_sz_vormonate=0.0,
                summe_gesetzliche_abzuege=0.0,
                summe_netto=0.0,
                bv_beitrag_monat=0.0,
                bv_beitrag_vormonate=round_cents(
                    exit_payslip.bv_beitrag_vormonate + exit_payslip.bv_beitrag_monat
                ),
                aliquoter_resturlaub_tage=0.0,
                jahressummen=exit_payslip.jahressummen,
            )

        annual = self.calculate_annual_payroll(salary_input)
        sz = annual.sonderzahlungen

        def split_compensation(
            m_res: MonthlyPayrollResult, modell: Gehaltsmodell, factor: float
        ) -> tuple[float, float, float, float, float]:
            target_total = round_cents(m_res.resultierender_endbetrag_brutto * factor)
            gehalt_val = round_cents(m_res.grundgehalt_brutto * factor)
            if modell == Gehaltsmodell.NORMAL:
                return (target_total, 0.0, 0.0, 0.0, 0.0)
            if modell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE:
                uest_total = round_cents(max(0.0, target_total - gehalt_val))
                uep_grdl = round_cents(uest_total * (2.0 / 3.0))
                zuschlag_total = round_cents(uest_total - uep_grdl)
                uep_zs_frei = min(zuschlag_total, round_cents(m_res.zulagen68_auto_aus_uep * factor))
                uep_zs_pfl = round_cents(max(0.0, zuschlag_total - uep_zs_frei))
                return (gehalt_val, uep_grdl, uep_zs_frei, uep_zs_pfl, 0.0)
            all_in_ueberz = round_cents(max(0.0, target_total - gehalt_val))
            return (gehalt_val, 0.0, 0.0, 0.0, all_in_ueberz)

        def compute_remaining_vacation(as_of: date) -> float:
            if as_of < entry_day:
                return 0.0
            vac_start = self._vacation_year_start(
                eintrittsdatum=entry_day,
                stichtag=as_of,
                modus=termination_input.urlaubsjahr_modus,
            )
            vac_year_end = _add_one_year_minus_one_day(vac_start)
            days_in_vac_year = _days_inclusive(vac_start, vac_year_end)
            worked_days_in_vac_year = max(0, _days_inclusive(vac_start, as_of))
            aliquote_tage = round_cents(
                termination_input.urlaubsmodell.annual_days
                * float(worked_days_in_vac_year)
                / float(days_in_vac_year)
            )
            offene_laufend = max(0.0, aliquote_tage - max(0.0, termination_input.konsumierte_urlaubstage))
            return round_cents(offene_laufend + max(0.0, termination_input.alturlaub_tage))

        def ongoing_bv_base(m_res: MonthlyPayrollResult, m_input: SalaryInput, factor: float) -> float:
            return (
                m_res.resultierender_endbetrag_brutto
                + m_res.zulagen68_manuell
                + (m_res.steuerfrei3_und124 if m_input.steuerfrei3_und124_sv_pflichtig else 0.0)
                + m_res.sachbezug
            ) * factor

        start_active_month = entry_month if (entry_year == year) else 1
        is_termination_month = termination_applies and (clamped_month == exit_month)

        if is_termination_month:
            term = self.calculate_termination(salary_input=salary_input, termination_input=termination_input)
            exit_input = salary_input.input_for_month(exit_month)
            exit_full_monthly = self.calculate_monthly_payroll(exit_input)
            factor = (
                1.0
                if (term.exit_month_worked_days == term.exit_month_total_days)
                else (float(term.exit_month_worked_days) / float(term.exit_month_total_days))
            )

            gehalt, uep_grdl, uep_zs_frei, uep_zs_pfl, all_in_ueberz = split_compensation(
                exit_full_monthly, exit_input.gehaltsmodell, factor
            )
            zul68_man = round_cents(exit_full_monthly.zulagen68_manuell * factor)
            sf26 = round_cents(exit_full_monthly.steuerfrei26 * factor)
            sf3_124 = round_cents(exit_full_monthly.steuerfrei3_und124 * factor)

            ongoing_lines_sum = round_cents(
                gehalt + uep_grdl + uep_zs_frei + uep_zs_pfl + all_in_ueberz + zul68_man + sf26 + sf3_124
            )
            cent_diff = round_cents(term.exit_month_gross - ongoing_lines_sum)
            if 0.0 < abs(cent_diff) <= 0.05:
                gehalt = round_cents(gehalt + cent_diff)

            uz = term.uz_differenz_brutto
            wr = term.wr_differenz_brutto
            uel = term.uel.total_brutto if term.uel is not None else 0.0
            summe_brutto = term.endabrechnung_brutto

            if term.sz_paid_sv_total > 0.0 or term.sz_paid_lst_total > 0.0:
                sv_sz = round_cents(term.sz_claim_sv_total + (term.uel.sv_total if term.uel is not None else 0.0))
                sv_sz_vormonate = round_cents(-term.sz_paid_sv_total)
                lst_sz = round_cents(
                    term.sz_claim_lst_beguenstigt
                    + term.sz_claim_lst_ueberhang
                    + (term.uel.lohnsteuer_total if term.uel is not None else 0.0)
                )
                lst_sz_vormonate = round_cents(-term.sz_paid_lst_total)
            else:
                sv_sz = round_cents(term.sz_differenz_sv + (term.uel.sv_total if term.uel is not None else 0.0))
                sv_sz_vormonate = 0.0
                lst_sz = round_cents(
                    term.sz_differenz_lst + (term.uel.lohnsteuer_total if term.uel is not None else 0.0)
                )
                lst_sz_vormonate = 0.0

            summe_abzuege = round_cents(
                term.exit_month_sv + sv_sz + sv_sz_vormonate + term.exit_month_lst + lst_sz + lst_sz_vormonate
            )
            summe_netto = round_cents(summe_brutto - summe_abzuege)

            bv_vormonate_base = 0.0
            if start_active_month < exit_month:
                for m in range(start_active_month, exit_month):
                    m_input = salary_input.input_for_month(m)
                    m_res = annual.monthly_breakdown[m - 1]
                    bv_vormonate_base += ongoing_bv_base(m_res, m_input, 1.0)
            bv_vormonate_base += term.uz_bereits_erhalten_brutto + term.wr_bereits_erhalten_brutto
            bv_vormonate = round_cents(bv_vormonate_base * self.params.bvk_rate)

            bv_monat_base = (
                ongoing_bv_base(exit_full_monthly, exit_input, factor)
                + term.sz_differenz_gesamt_brutto
                + uel
            )
            bv_monat = round_cents(max(0.0, bv_monat_base) * self.params.bvk_rate)

            resturlaub = term.uel.gesamt_offene_tage if term.uel is not None else compute_remaining_vacation(exit_day)

            ytd_bezuege_ohne26 = 0.0
            ytd_zul68 = 0.0
            ytd_sf26 = 0.0
            ytd_sf3_124 = 0.0
            ytd_sv_lfd = 0.0
            ytd_lst_lfd = 0.0
            ytd_sachbezug = 0.0
            if start_active_month <= exit_month:
                for m in range(start_active_month, exit_month + 1):
                    if m == exit_month:
                        ytd_bezuege_ohne26 += round_cents(exit_full_monthly.bezuege_ohne26_entgelt * factor)
                        ytd_zul68 += round_cents(exit_full_monthly.zulagen68_steuerfrei_gesamt * factor)
                        ytd_sf26 += sf26
                        ytd_sf3_124 += sf3_124
                        ytd_sv_lfd += term.exit_month_sv
                        ytd_lst_lfd += term.exit_month_lst
                        ytd_sachbezug += round_cents(exit_full_monthly.sachbezug * factor)
                    else:
                        m_res = annual.monthly_breakdown[m - 1]
                        ytd_bezuege_ohne26 += m_res.bezuege_ohne26_entgelt
                        ytd_zul68 += m_res.zulagen68_steuerfrei_gesamt
                        ytd_sf26 += m_res.steuerfrei26
                        ytd_sf3_124 += m_res.steuerfrei3_und124
                        ytd_sv_lfd += m_res.sv.total
                        ytd_lst_lfd += m_res.lohnsteuer
                        ytd_sachbezug += m_res.sachbezug

            ytd_sz67_12 = round_cents(
                max(0.0, term.uz_anspruch_brutto + term.wr_anspruch_brutto - term.kontrollsechstel_ueberhang)
            )
            ytd_sv_sz = round_cents(term.sz_claim_sv_total + (term.uel.sv_total if term.uel is not None else 0.0))
            ytd_lst_sz = round_cents(
                term.sz_claim_lst_beguenstigt
                + term.sz_claim_lst_ueberhang
                + (term.uel.lohnsteuer_total if term.uel is not None else 0.0)
            )
            ytd_netto = round_cents(
                (ytd_bezuege_ohne26 + ytd_sf26 - ytd_sachbezug)
                - ytd_sv_lfd
                - ytd_lst_lfd
                + term.uz_anspruch_brutto
                + term.wr_anspruch_brutto
                + uel
                - ytd_sv_sz
                - ytd_lst_sz
            )

            jahressummen = LohnzettelBreakdown(
                bezuege_ohne26_entgelt=round_cents(ytd_bezuege_ohne26),
                zulagen_zuschlaege68=round_cents(ytd_zul68),
                steuerfrei26=round_cents(ytd_sf26),
                steuerfrei3_und124=round_cents(ytd_sf3_124),
                sv_beitrag_laufend=round_cents(ytd_sv_lfd),
                lst_beitrag_laufend=round_cents(ytd_lst_lfd),
                bezuege67_abs1_und2=ytd_sz67_12,
                jahressechstel=term.kontrollsechstel,
                ueberhang67_abs1_und2=term.kontrollsechstel_ueberhang,
                bezuege67_abs3_bis8=uel,
                sv_beitrag_sz=ytd_sv_sz,
                lst_beitrag_sz=ytd_lst_sz,
                endbetrag_netto=ytd_netto,
            )

            return MonthlyPayslipResult(
                year=year,
                month=clamped_month,
                is_after_termination=False,
                is_termination_month=True,
                termination_date=exit_day,
                worked_days_in_month=term.exit_month_worked_days,
                total_days_in_month=term.exit_month_total_days,
                gehalt_brutto=gehalt,
                uest_pauschale_grundlohn=uep_grdl,
                uest_pauschale_zuschlag_frei=uep_zs_frei,
                uest_pauschale_zuschlag_pflichtig=uep_zs_pfl,
                all_in_ueberzahlung=all_in_ueberz,
                zulagen68_manuell=zul68_man,
                steuerfrei26=sf26,
                steuerfrei3_und124=sf3_124,
                urlaubszuschuss=uz,
                weihnachtsremuneration=wr,
                extra_bonus=0.0,
                urlaubsersatzleistung=uel,
                summe_brutto=summe_brutto,
                sv_beitrag_laufend=term.exit_month_sv,
                sv_beitrag_sz=sv_sz,
                sv_beitrag_sz_vormonate=sv_sz_vormonate,
                lst_beitrag_laufend=term.exit_month_lst,
                lst_beitrag_sz=lst_sz,
                lst_beitrag_sz_vormonate=lst_sz_vormonate,
                summe_gesetzliche_abzuege=summe_abzuege,
                summe_netto=summe_netto,
                bv_beitrag_monat=bv_monat,
                bv_beitrag_vormonate=bv_vormonate,
                aliquoter_resturlaub_tage=resturlaub,
                jahressummen=jahressummen,
            )

        # Regular (non-termination) month
        total_days = _days_in_month(year, clamped_month)
        month_end = date(year, clamped_month, total_days)

        m_input = salary_input.input_for_month(clamped_month)
        m_res = annual.monthly_breakdown[clamped_month - 1]
        gehalt, uep_grdl, uep_zs_frei, uep_zs_pfl, all_in_ueberz = split_compensation(
            m_res, m_input.gehaltsmodell, 1.0
        )

        uz_gross = sz.urlaubszuschuss.gross if clamped_month == salary_input.uz_payout_month else 0.0
        wr_gross = sz.weihnachtsremuneration.gross if clamped_month == salary_input.wr_payout_month else 0.0
        bonus_gross = (
            (sz.extra_bonus.gross if sz.extra_bonus is not None else 0.0)
            if clamped_month == salary_input.wr_payout_month
            else 0.0
        )
        b67_38_gross = sz.bezuege67_abs3_bis8_brutto if clamped_month == 12 else 0.0

        summe_brutto = round_cents(
            gehalt
            + uep_grdl
            + uep_zs_frei
            + uep_zs_pfl
            + all_in_ueberz
            + m_res.zulagen68_manuell
            + m_res.steuerfrei26
            + m_res.steuerfrei3_und124
            + uz_gross
            + wr_gross
            + bonus_gross
            + b67_38_gross
        )

        sv_sz = round_cents(
            (sz.urlaubszuschuss.sv.total if clamped_month == salary_input.uz_payout_month else 0.0)
            + (
                (
                    sz.weihnachtsremuneration.sv.total
                    + (sz.extra_bonus.sv.total if sz.extra_bonus is not None else 0.0)
                )
                if clamped_month == salary_input.wr_payout_month
                else 0.0
            )
        )
        lst_sz = round_cents(
            (
                sz.urlaubszuschuss.lohnsteuer_total
                if clamped_month == salary_input.uz_payout_month
                else 0.0
            )
            + (
                (
                    sz.weihnachtsremuneration.lohnsteuer_total
                    + (sz.extra_bonus.lohnsteuer_total if sz.extra_bonus is not None else 0.0)
                )
                if clamped_month == salary_input.wr_payout_month
                else 0.0
            )
            + (sz.bezuege67_abs3_bis8_lst if clamped_month == 12 else 0.0)
        )

        summe_abzuege = round_cents(m_res.sv.total + sv_sz + m_res.lohnsteuer + lst_sz)
        summe_netto = round_cents(summe_brutto - summe_abzuege)

        bv_monat_base = ongoing_bv_base(m_res, m_input, 1.0) + uz_gross + wr_gross + bonus_gross
        bv_monat = round_cents(bv_monat_base * self.params.bvk_rate)

        bv_vormonate_base = 0.0
        if start_active_month < clamped_month:
            for m in range(start_active_month, clamped_month):
                pm_input = salary_input.input_for_month(m)
                pm_res = annual.monthly_breakdown[m - 1]
                bv_vormonate_base += ongoing_bv_base(pm_res, pm_input, 1.0)
                if m == salary_input.uz_payout_month:
                    bv_vormonate_base += sz.urlaubszuschuss.gross
                if m == salary_input.wr_payout_month:
                    bv_vormonate_base += sz.weihnachtsremuneration.gross + (
                        sz.extra_bonus.gross if sz.extra_bonus is not None else 0.0
                    )
        bv_vormonate = round_cents(bv_vormonate_base * self.params.bvk_rate)

        resturlaub = compute_remaining_vacation(month_end)

        ytd_bezuege_ohne26 = 0.0
        ytd_zul68 = 0.0
        ytd_sf26 = 0.0
        ytd_sf3_124 = 0.0
        ytd_sv_lfd = 0.0
        ytd_lst_lfd = 0.0
        ytd_sechstel_base = 0.0
        ytd_netto = 0.0
        active_months = 0

        if start_active_month <= clamped_month:
            for m in range(start_active_month, clamped_month + 1):
                ym_res = annual.monthly_breakdown[m - 1]
                ytd_bezuege_ohne26 += ym_res.bezuege_ohne26_entgelt
                ytd_zul68 += ym_res.zulagen68_steuerfrei_gesamt
                ytd_sf26 += ym_res.steuerfrei26
                ytd_sf3_124 += ym_res.steuerfrei3_und124
                ytd_sv_lfd += ym_res.sv.total
                ytd_lst_lfd += ym_res.lohnsteuer
                ytd_sechstel_base += (
                    ym_res.resultierender_endbetrag_brutto + ym_res.zulagen68_manuell + ym_res.sachbezug
                )
                ytd_netto += ym_res.netto
                active_months += 1

        ytd_sz67_12 = 0.0
        ytd_ueberhang = 0.0
        ytd_sv_sz = 0.0
        ytd_lst_sz = 0.0
        ytd_sz67_38 = 0.0

        if clamped_month >= salary_input.uz_payout_month and salary_input.uz_payout_month >= start_active_month:
            ytd_sz67_12 += sz.urlaubszuschuss.within_jahressechstel
            ytd_ueberhang += sz.urlaubszuschuss.sechstelueberhang
            ytd_sv_sz += sz.urlaubszuschuss.sv.total
            ytd_lst_sz += sz.urlaubszuschuss.lohnsteuer_total
            ytd_netto += sz.urlaubszuschuss.netto

        if clamped_month >= salary_input.wr_payout_month and salary_input.wr_payout_month >= start_active_month:
            ytd_sz67_12 += sz.weihnachtsremuneration.within_jahressechstel + (
                sz.extra_bonus.within_jahressechstel if sz.extra_bonus is not None else 0.0
            )
            ytd_ueberhang += sz.weihnachtsremuneration.sechstelueberhang + (
                sz.extra_bonus.sechstelueberhang if sz.extra_bonus is not None else 0.0
            )
            ytd_sv_sz += sz.weihnachtsremuneration.sv.total + (
                sz.extra_bonus.sv.total if sz.extra_bonus is not None else 0.0
            )
            ytd_lst_sz += sz.weihnachtsremuneration.lohnsteuer_total + (
                sz.extra_bonus.lohnsteuer_total if sz.extra_bonus is not None else 0.0
            )
            ytd_netto += sz.weihnachtsremuneration.netto + (
                sz.extra_bonus.netto if sz.extra_bonus is not None else 0.0
            )

        if clamped_month == 12:
            ytd_sz67_38 = sz.bezuege67_abs3_bis8_brutto
            ytd_lst_sz += sz.bezuege67_abs3_bis8_lst
            ytd_netto += sz.bezuege67_abs3_bis8_netto

        if clamped_month == 12:
            ytd_j6 = sz.jahressechstel
        elif active_months > 0:
            ytd_j6 = round_cents((ytd_sechstel_base / float(active_months)) * 12.0 / 6.0)
        else:
            ytd_j6 = 0.0

        jahressummen = LohnzettelBreakdown(
            bezuege_ohne26_entgelt=round_cents(ytd_bezuege_ohne26),
            zulagen_zuschlaege68=round_cents(ytd_zul68),
            steuerfrei26=round_cents(ytd_sf26),
            steuerfrei3_und124=round_cents(ytd_sf3_124),
            sv_beitrag_laufend=round_cents(ytd_sv_lfd),
            lst_beitrag_laufend=round_cents(ytd_lst_lfd),
            bezuege67_abs1_und2=round_cents(ytd_sz67_12),
            jahressechstel=ytd_j6,
            ueberhang67_abs1_und2=round_cents(ytd_ueberhang),
            bezuege67_abs3_bis8=round_cents(ytd_sz67_38),
            sv_beitrag_sz=round_cents(ytd_sv_sz),
            lst_beitrag_sz=round_cents(ytd_lst_sz),
            endbetrag_netto=round_cents(ytd_netto),
        )

        return MonthlyPayslipResult(
            year=year,
            month=clamped_month,
            is_after_termination=False,
            is_termination_month=False,
            termination_date=None,
            worked_days_in_month=total_days,
            total_days_in_month=total_days,
            gehalt_brutto=gehalt,
            uest_pauschale_grundlohn=uep_grdl,
            uest_pauschale_zuschlag_frei=uep_zs_frei,
            uest_pauschale_zuschlag_pflichtig=uep_zs_pfl,
            all_in_ueberzahlung=all_in_ueberz,
            zulagen68_manuell=m_res.zulagen68_manuell,
            steuerfrei26=m_res.steuerfrei26,
            steuerfrei3_und124=m_res.steuerfrei3_und124,
            urlaubszuschuss=uz_gross,
            weihnachtsremuneration=wr_gross,
            extra_bonus=bonus_gross,
            urlaubsersatzleistung=0.0,
            summe_brutto=summe_brutto,
            sv_beitrag_laufend=m_res.sv.total,
            sv_beitrag_sz=sv_sz,
            sv_beitrag_sz_vormonate=0.0,
            lst_beitrag_laufend=m_res.lohnsteuer,
            lst_beitrag_sz=lst_sz,
            lst_beitrag_sz_vormonate=0.0,
            summe_gesetzliche_abzuege=summe_abzuege,
            summe_netto=summe_netto,
            bv_beitrag_monat=bv_monat,
            bv_beitrag_vormonate=bv_vormonate,
            aliquoter_resturlaub_tage=resturlaub,
            jahressummen=jahressummen,
        )
