"""Unit tests for Austrian payroll 2026 (1:1 port of AustrianPayrollTests.swift + edge cases)."""

from __future__ import annotations

import json
from datetime import date

import pytest

from gehalt_at import (
    AliquotierungBasis,
    AustrianPayrollCalculator,
    Bundesland,
    Gehaltsmodell,
    GehaltSection,
    Kuendigungsart,
    PendlerpauschaleTyp,
    SalaryAdjustment,
    SalaryInput,
    SZBemessungsModus,
    TerminationInput,
    UrlaubsjahrModus,
    Urlaubsmodell,
    round_cents,
)
from gehalt_at.json_exporter import export_section_json

calc = AustrianPayrollCalculator()


def test_geringfuegigkeit_2026():
    at_limit = calc.calculate_monthly_payroll(
        SalaryInput(gross_monthly=551.10, bundesland=Bundesland.WIEN)
    )
    assert at_limit.sv.is_geringfuegig is True
    assert at_limit.sv.total == 0.0
    assert at_limit.lohnsteuer == 0.0
    assert at_limit.netto == 551.10

    above_limit = calc.calculate_monthly_payroll(
        SalaryInput(gross_monthly=551.11, bundesland=Bundesland.WIEN)
    )
    assert above_limit.sv.is_geringfuegig is False
    assert above_limit.sv.total > 0.0


def test_av_tiering_2026():
    assert calc.av_rate(2_000.0) == 0.00
    assert calc.av_rate(2_225.0) == 0.00
    assert calc.av_rate(2_300.0) == 0.01
    assert calc.av_rate(2_500.0) == 0.02
    assert calc.av_rate(3_000.0) == 0.0295


def test_wien_vs_rest_austria_2026():
    rest = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.NIEDEROESTERREICH)
    )
    wien = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN)
    )

    assert rest.monthly.sv.total == 632.45
    assert wien.monthly.sv.total == 641.20
    assert round_cents(wien.monthly.sv.total - rest.monthly.sv.total) == 8.75

    # Sonderzahlungen are exempt from WF & AK -> identical 17.07 % SV nationwide
    assert rest.sonderzahlungen.urlaubszuschuss.sv.total == 597.45
    assert wien.sonderzahlungen.urlaubszuschuss.sv.total == 597.45


def test_hbg_2026():
    high = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=8_000.0, bundesland=Bundesland.OBEROESTERREICH)
    )
    assert high.monthly.sv.is_capped_at_hbg is True
    assert high.monthly.sv.beitragsgrundlage == 6_930.0
    assert high.monthly.sv.total == 1_252.26

    # 13th uses 8.000 €, 14th uses remaining 5.860 € of 13.860 € annual SZ HBG
    assert high.sonderzahlungen.urlaubszuschuss.sv.beitragsgrundlage == 8_000.0
    assert high.sonderzahlungen.weihnachtsremuneration.sv.beitragsgrundlage == 5_860.0
    assert high.sonderzahlungen.sz_hbg_used == 13_860.0


def test_tax_tariff_continuity_2026():
    boundaries = [
        (13_539.0, 0.0),
        (21_992.0, 1_690.60),
        (36_458.0, 6_030.40),
        (70_365.0, 19_593.20),
        (104_859.0, 36_150.32),
        (1_000_000.0, 483_720.82),
        (1_100_000.0, 538_720.82),
    ]
    for income, expected in boundaries:
        tax, _ = calc.calculate_annual_tariff_tax(income)
        assert tax == expected

        below, _ = calc.calculate_annual_tariff_tax(income - 0.01)
        above, _ = calc.calculate_annual_tariff_tax(income + 0.01)
        assert abs(above - below) < 0.02


def test_sonderzahlungen_2026():
    # Standard 3.500 € Rest AT
    std = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.STEIERMARK)
    )
    assert std.sonderzahlungen.urlaubszuschuss.netto == 2_765.60
    assert std.sonderzahlungen.weihnachtsremuneration.netto == 2_728.40
    assert (
        round_cents(
            std.sonderzahlungen.urlaubszuschuss.netto
            - std.sonderzahlungen.weihnachtsremuneration.netto
        )
        == 37.20
    )

    # Freigrenze: J6 <= 2.615 € -> 0 € LSt
    low = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=1_200.0, bundesland=Bundesland.TIROL)
    )
    assert low.sonderzahlungen.jahressechstel == 2_400.0
    assert low.sonderzahlungen.freigrenze_applied is True
    assert low.sonderzahlungen.total_lohnsteuer == 0.0

    # Einschleifregelung: J6 = 3.100 € (> 2.615 €)
    einschleif = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=1_550.0, bundesland=Bundesland.SALZBURG)
    )
    assert einschleif.sonderzahlungen.einschleifregelung_applied is True
    assert einschleif.sonderzahlungen.total_lohnsteuer == 51.68

    # Sechstelüberhang with extra bonus
    bonus = calc.calculate_annual_payroll(
        SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN, extra_bonus_brutto=2_000.0)
    )
    assert bonus.sonderzahlungen.total_sechstelueberhang == 2_000.0
    assert bonus.sonderzahlungen.extra_bonus is not None
    assert bonus.sonderzahlungen.extra_bonus.lohnsteuer_ueberhang > 0.0


def test_credits_and_sachbezug_2026():
    base = calc.calculate_monthly_payroll(
        SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN)
    )
    with_pendler = calc.calculate_monthly_payroll(
        SalaryInput(
            gross_monthly=3_500.0,
            bundesland=Bundesland.WIEN,
            pendlerpauschale=PendlerpauschaleTyp.KLEIN_20_BIS_40,
            pendler_km=30,
        )
    )
    assert with_pendler.annual_credits_total == 496.0 + 30.0 * 6.0
    assert with_pendler.lohnsteuer < base.lohnsteuer

    with_kids = calc.calculate_monthly_payroll(
        SalaryInput(gross_monthly=2_000.0, bundesland=Bundesland.WIEN, kinder_unter18=3)
    )
    assert with_kids.lohnsteuer == 0.0

    with_sachbezug = calc.calculate_monthly_payroll(
        SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN, sachbezug_monthly=500.0)
    )
    assert with_sachbezug.sv.total > base.sv.total
    assert with_sachbezug.lohnsteuer > base.lohnsteuer
    assert with_sachbezug.netto < base.netto


def test_termination_and_uel():
    salary = SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN)

    # 1. Standard 01.01.2026 - 30.06.2026 (181 / 365 days)
    june_exit = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2025, 1, 1),
            stichtag=date(2026, 6, 30),
            include_urlaubsersatzleistung=False,
        ),
    )
    assert june_exit.is_valid_date_range is True
    assert june_exit.days_in_year == 365
    assert june_exit.days_employed_in_year == 181
    assert june_exit.exit_month_worked_days == 30
    assert june_exit.exit_month_gross == 3_500.0
    expected_aliquot = round_cents(3_500.0 * 181.0 / 365.0)
    assert june_exit.uz_anspruch_brutto == expected_aliquot
    assert june_exit.wr_anspruch_brutto == expected_aliquot

    # 2. Mid-month 15.05.2026 (15 / 31 days in May)
    mid_may = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2024, 1, 1),
            stichtag=date(2026, 5, 15),
            include_urlaubsersatzleistung=False,
        ),
    )
    assert mid_may.exit_month_worked_days == 15
    assert mid_may.exit_month_total_days == 31
    assert mid_may.exit_month_gross == round_cents(3_500.0 * 15.0 / 31.0)

    # 3. Rückverrechnung when full UZ (3.500 €) already paid before 30.06.2026
    clawback = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2025, 1, 1),
            stichtag=date(2026, 6, 30),
            already_paid_uz_brutto=3_500.0,
            already_paid_wr_brutto=0.0,
            include_urlaubsersatzleistung=False,
        ),
    )
    assert clawback.uz_differenz_brutto < 0.0
    assert clawback.wr_differenz_brutto > 0.0
    assert clawback.sz_differenz_gesamt_brutto == round_cents(2.0 * expected_aliquot - 3_500.0)
    assert round_cents(clawback.uz_anspruch_netto + clawback.wr_anspruch_netto) == clawback.sz_claim_netto_total
    assert round_cents(clawback.uz_paid_netto + clawback.wr_paid_netto) == clawback.sz_paid_netto_total
    assert round_cents(clawback.sz_claim_netto_total - clawback.sz_paid_netto_total) == clawback.sz_differenz_netto

    # 4. Mid-year entry 01.03.2026 - 30.06.2026 = 122 / 365 days
    mid_entry = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2026, 3, 1),
            stichtag=date(2026, 6, 30),
            include_urlaubsersatzleistung=False,
        ),
    )
    assert mid_entry.days_employed_in_year == 122

    # 5. Leap year 2028: 01.01.2028 - 30.06.2028 = 182 / 366 days
    leap = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2025, 1, 1),
            stichtag=date(2028, 6, 30),
            include_urlaubsersatzleistung=False,
        ),
    )
    assert leap.days_in_year == 366
    assert leap.days_employed_in_year == 182

    # 6. Urlaubsersatzleistung (25 AT / Teiler 22 + Alturlaub)
    uel_case = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2025, 1, 1),
            stichtag=date(2026, 6, 30),
            include_urlaubsersatzleistung=True,
            urlaubsmodell=Urlaubsmodell.ARBEITSTAGE_25,
            urlaubsjahr_modus=UrlaubsjahrModus.EINTRITTSDATUM,
            konsumierte_urlaubstage=5.0,
            alturlaub_tage=3.0,
        ),
    )
    uel = uel_case.uel
    assert uel is not None
    assert uel.aliquote_tage_laufendes_jahr == round_cents(25.0 * 181.0 / 365.0)
    assert uel.alturlaub_tage == 3.0
    assert uel.gesamt_offene_tage == round_cents(uel.offene_tage_laufendes_jahr + 3.0)
    assert uel.total_brutto > 0.0
    assert uel.sv_verlaengerung_kalendertage > 0

    # 7. Begründete Entlassung with SZ-Verlust
    entlassung = calc.calculate_termination(
        salary_input=salary,
        termination_input=TerminationInput(
            eintrittsdatum=date(2025, 1, 1),
            stichtag=date(2026, 6, 30),
            kuendigungsart=Kuendigungsart.BEGRUENDETE_ENTLASSUNG,
            sz_verlust_bei_entlassung=True,
            include_urlaubsersatzleistung=False,
        ),
    )
    assert entlassung.uz_anspruch_brutto == 0.0
    assert entlassung.wr_anspruch_brutto == 0.0


def test_ueberstundenpauschale_2026():
    with_auto68 = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        gehaltsmodell=Gehaltsmodell.UEBERSTUNDENPAUSCHALE,
        ueberstundenpauschale_monat=600.0,
        pauschalierte_ueberstunden=10.0,
        ueberstunden_teiler=167.0,
        auto_extract_paragraph68_abs2=True,
        uep_in_sonderzahlungen=False,
    )
    without_auto68 = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        gehaltsmodell=Gehaltsmodell.UEBERSTUNDENPAUSCHALE,
        ueberstundenpauschale_monat=600.0,
        pauschalierte_ueberstunden=10.0,
        ueberstunden_teiler=167.0,
        auto_extract_paragraph68_abs2=False,
        uep_in_sonderzahlungen=False,
    )

    res_auto = calc.calculate_annual_payroll(with_auto68)
    res_no_auto = calc.calculate_annual_payroll(without_auto68)

    assert res_auto.monthly.grundgehalt_brutto == 3_500.0
    assert res_auto.monthly.uep_oder_all_in_anteil == 600.0
    assert res_auto.monthly.resultierender_endbetrag_brutto == 4_100.0
    assert res_auto.monthly.zulagen68_auto_aus_uep == 104.79
    assert res_auto.monthly.sv.total == res_no_auto.monthly.sv.total
    assert res_auto.monthly.lohnsteuer < res_no_auto.monthly.lohnsteuer
    assert res_auto.sonderzahlungen.urlaubszuschuss.gross == 3_500.0

    with_uep_in_sz = with_auto68.model_copy(update={"uep_in_sonderzahlungen": True})
    res_sz = calc.calculate_annual_payroll(with_uep_in_sz)
    assert res_sz.sonderzahlungen.urlaubszuschuss.gross == 4_100.0

    # Cap at 15 hours / 170 € in 2026
    capped_input = SalaryInput(
        gross_monthly=5_000.0,
        bundesland=Bundesland.WIEN,
        gehaltsmodell=Gehaltsmodell.UEBERSTUNDENPAUSCHALE,
        ueberstundenpauschale_monat=2_000.0,
        pauschalierte_ueberstunden=20.0,
        ueberstunden_teiler=167.0,
        auto_extract_paragraph68_abs2=True,
    )
    capped_res = calc.calculate_monthly_payroll(capped_input)
    assert capped_res.zulagen68_auto_aus_uep == 170.0


def test_all_in_vereinbarung():
    all_in_input = SalaryInput(
        gross_monthly=4_800.0,
        bundesland=Bundesland.NIEDEROESTERREICH,
        gehaltsmodell=Gehaltsmodell.ALL_IN,
        all_in_grundgehalt_monat=3_600.0,
        pauschalierte_ueberstunden=12.0,
        ueberstunden_teiler=167.0,
        auto_extract_paragraph68_abs2=True,
    )
    res = calc.calculate_annual_payroll(all_in_input)
    assert res.monthly.grundgehalt_brutto == 3_600.0
    assert res.monthly.uep_oder_all_in_anteil == 1_200.0
    assert res.monthly.resultierender_endbetrag_brutto == 4_800.0
    assert res.monthly.zulagen68_auto_aus_uep > 0.0
    assert res.sonderzahlungen.urlaubszuschuss.gross == 4_800.0
    assert res.sonderzahlungen.weihnachtsremuneration.gross == 4_800.0


def test_lohnzettel_all_12_fields_and_reconciliation():
    inp = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        zulagen_zuschlaege68_manuell_monat=100.0,
        steuerfrei26_monat=80.0,
        steuerfrei3_und124_monat=50.0,
        steuerfrei3_und124_sv_pflichtig=False,
        bezuege67_abs3_bis8_jahr=2_000.0,
        extra_bonus_brutto=1_000.0,
    )
    res = calc.calculate_annual_payroll(inp)
    m = res.monthly
    lz = res.lohnzettel_jahr

    assert m.bezuege_ohne26_entgelt == 3_650.0
    assert m.sv.beitragsgrundlage == 3_600.0
    assert lz.bezuege_ohne26_entgelt == 43_800.0
    assert lz.zulagen_zuschlaege68 == 1_200.0
    assert lz.steuerfrei26 == 960.0
    assert lz.steuerfrei3_und124 == 600.0
    assert lz.jahressechstel == 7_200.0
    assert lz.bezuege67_abs1_und2 == 7_200.0
    assert lz.ueberhang67_abs1_und2 == 800.0
    assert lz.bezuege67_abs3_bis8 == 2_000.0
    assert lz.sv_beitrag_laufend == round_cents(m.sv.total * 12.0)
    assert lz.lst_beitrag_laufend == round_cents(m.lohnsteuer * 12.0)
    assert lz.sv_beitrag_sz == res.sonderzahlungen.total_sv
    assert lz.lst_beitrag_sz == res.sonderzahlungen.total_lohnsteuer
    assert lz.endbetrag_netto == res.annual_netto

    sv_pflichtig = inp.model_copy(update={"steuerfrei3_und124_sv_pflichtig": True})
    res_sv = calc.calculate_monthly_payroll(sv_pflichtig)
    assert res_sv.sv.beitragsgrundlage == 3_650.0


def test_termination_lohnzettel_and_sz_brutto_netto():
    salary = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        gehaltsmodell=Gehaltsmodell.UEBERSTUNDENPAUSCHALE,
        ueberstundenpauschale_monat=400.0,
        uep_in_sonderzahlungen=False,
        steuerfrei26_monat=50.0,
    )
    term_input = TerminationInput(
        eintrittsdatum=date(2025, 1, 1),
        stichtag=date(2026, 6, 30),
        include_urlaubsersatzleistung=True,
        konsumierte_urlaubstage=5.0,
    )
    term = calc.calculate_termination(salary, term_input)

    assert term.uz_anspruch_brutto > 0.0
    assert term.uz_anspruch_netto > 0.0
    assert term.uz_anspruch_netto < term.uz_anspruch_brutto
    assert term.wr_anspruch_brutto > 0.0
    assert term.wr_anspruch_netto > 0.0
    assert term.wr_anspruch_netto < term.wr_anspruch_brutto
    assert term.lohnzettel_endabrechnung.steuerfrei26 == 50.0
    assert term.lohnzettel_endabrechnung.bezuege67_abs3_bis8 == (term.uel.total_brutto if term.uel else 0.0)
    assert term.lohnzettel_endabrechnung.endbetrag_netto == term.endabrechnung_netto

    assert term.exit_month_sv_breakdown.total == term.exit_month_sv
    assert round_cents(term.sz_diff_kv + term.sz_diff_pv + term.sz_diff_av) == term.sz_differenz_sv
    assert round_cents(term.sz_diff_lst_beguenstigt + term.sz_diff_lst_ueberhang) == term.sz_differenz_lst

    uel = term.uel
    assert uel is not None
    assert round_cents(uel.sv_laufend + uel.sv_sz) == uel.sv_total
    assert round_cents(uel.lst_laufend + uel.lst_sz_beguenstigt + uel.lst_sz_ueberhang) == uel.lohnsteuer_total
    assert round_cents(term.exit_month_sv + term.sz_differenz_sv + uel.sv_total) == term.endabrechnung_sv
    assert round_cents(term.exit_month_lst + term.sz_differenz_lst + uel.lohnsteuer_total) == term.endabrechnung_lst
    assert round_cents(term.uz_anspruch_netto + term.wr_anspruch_netto) == term.sz_claim_netto_total
    assert round_cents(term.uz_paid_netto + term.wr_paid_netto) == term.sz_paid_netto_total
    assert round_cents(term.sz_claim_netto_total - term.sz_paid_netto_total) == term.sz_differenz_netto


def test_mid_year_raise_faelligkeitsprinzip_and_kontrollsechstel():
    inp = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        uz_payout_month=6,
        wr_payout_month=11,
        gehaltsanpassungen=[
            SalaryAdjustment(effective_month=5, new_gross_monthly=4_500.0, bezeichnung="Beförderung")
        ],
        sz_bemessungs_modus=SZBemessungsModus.FAELLIGKEITSPRINZIP,
    )
    res = calc.calculate_annual_payroll(inp)

    assert res.has_mid_year_adjustments is True
    assert len(res.monthly_breakdown) == 12
    for m in range(0, 4):
        assert res.monthly_breakdown[m].gross_cash == 3_500.0
    for m in range(4, 12):
        assert res.monthly_breakdown[m].gross_cash == 4_500.0
    assert res.sonderzahlungen.jahressechstel == 8_333.33
    assert res.sonderzahlungen.urlaubszuschuss.gross == 4_500.0
    assert res.sonderzahlungen.weihnachtsremuneration.gross == 4_500.0
    assert res.sonderzahlungen.total_sechstelueberhang == 666.67
    assert res.lohnzettel_jahr.endbetrag_netto == res.annual_netto


def test_mid_year_part_time_mischberechnung():
    inp = SalaryInput(
        gross_monthly=4_000.0,
        bundesland=Bundesland.WIEN,
        gehaltsanpassungen=[
            SalaryAdjustment(effective_month=7, new_gross_monthly=2_000.0, bezeichnung="Teilzeit 50 %")
        ],
        sz_bemessungs_modus=SZBemessungsModus.MISCHBERECHNUNG,
    )
    res = calc.calculate_annual_payroll(inp)

    assert res.sonderzahlungen.urlaubszuschuss.gross == 3_000.0
    assert res.sonderzahlungen.weihnachtsremuneration.gross == 3_000.0
    assert res.sonderzahlungen.jahressechstel == 6_000.0
    assert res.sonderzahlungen.total_sechstelueberhang == 0.0
    assert res.estimated_anv_refund > 0.0
    assert res.lohnzettel_jahr.endbetrag_netto == res.annual_netto


def test_termination_with_mid_year_adjustment():
    salary = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        gehaltsanpassungen=[
            SalaryAdjustment(effective_month=4, new_gross_monthly=4_200.0, bezeichnung="Gehaltserhöhung")
        ],
        sz_bemessungs_modus=SZBemessungsModus.FAELLIGKEITSPRINZIP,
    )
    term_input = TerminationInput(
        eintrittsdatum=date(2025, 1, 1),
        stichtag=date(2026, 6, 30),
        include_urlaubsersatzleistung=False,
    )
    term = calc.calculate_termination(salary, term_input)

    assert term.exit_month_gross == 4_200.0
    assert term.ytd_laufend_brutto == 23_100.0
    assert term.kontrollsechstel == 3_850.0
    assert term.lohnzettel_endabrechnung.endbetrag_netto == term.endabrechnung_netto


def test_monthly_payslip_regular_with_uep_and_uz():
    salary = SalaryInput(
        gross_monthly=3_500.0,
        bundesland=Bundesland.WIEN,
        gehaltsmodell=Gehaltsmodell.UEBERSTUNDENPAUSCHALE,
        ueberstundenpauschale_monat=600.0,
        pauschalierte_ueberstunden=10.0,
        ueberstunden_teiler=167.0,
        auto_extract_paragraph68_abs2=True,
        uep_in_sonderzahlungen=False,
        uz_payout_month=6,
        wr_payout_month=11,
    )
    term_input = TerminationInput(
        eintrittsdatum=date(2025, 1, 1),
        stichtag=date(2026, 6, 30),
    )
    payslip = calc.calculate_monthly_payslip(
        salary_input=salary,
        termination_input=term_input,
        year=2026,
        month=6,
        consider_termination=False,
    )

    assert payslip.is_after_termination is False
    assert payslip.is_termination_month is False
    assert payslip.gehalt_brutto == 3_500.0
    assert payslip.uest_pauschale_grundlohn == 400.0
    assert payslip.uest_pauschale_zuschlag_frei == 104.79
    assert payslip.uest_pauschale_zuschlag_pflichtig == 95.21
    assert (
        round_cents(
            payslip.uest_pauschale_grundlohn
            + payslip.uest_pauschale_zuschlag_frei
            + payslip.uest_pauschale_zuschlag_pflichtig
        )
        == 600.0
    )
    assert payslip.urlaubszuschuss == 3_500.0
    assert payslip.summe_brutto == 7_600.0
    assert payslip.summe_netto == round_cents(payslip.summe_brutto - payslip.summe_gesetzliche_abzuege)
    assert payslip.bv_beitrag_monat > 0.0
    assert payslip.bv_beitrag_vormonate > 0.0
    assert payslip.aliquoter_resturlaub_tage > 0.0
    assert payslip.jahressummen.bezuege_ohne26_entgelt == 24_600.0


def test_monthly_payslip_termination_month_reconciliation():
    salary = SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN)
    term_input = TerminationInput(
        eintrittsdatum=date(2025, 1, 1),
        stichtag=date(2026, 6, 30),
        already_paid_uz_brutto=3_500.0,
        already_paid_wr_brutto=0.0,
        include_urlaubsersatzleistung=True,
        konsumierte_urlaubstage=5.0,
    )

    term = calc.calculate_termination(salary, term_input)
    exit_payslip = calc.calculate_monthly_payslip(
        salary_input=salary,
        termination_input=term_input,
        year=2026,
        month=6,
        consider_termination=True,
    )

    assert exit_payslip.is_termination_month is True
    assert exit_payslip.is_after_termination is False
    assert exit_payslip.summe_brutto == term.endabrechnung_brutto
    assert exit_payslip.summe_gesetzliche_abzuege == round_cents(
        term.endabrechnung_sv + term.endabrechnung_lst
    )
    assert exit_payslip.summe_netto == term.endabrechnung_netto
    assert exit_payslip.sv_beitrag_sz_vormonate < 0.0
    assert exit_payslip.lst_beitrag_sz_vormonate < 0.0
    assert exit_payslip.jahressummen.jahressechstel == term.kontrollsechstel

    after_payslip = calc.calculate_monthly_payslip(
        salary_input=salary,
        termination_input=term_input,
        year=2026,
        month=7,
        consider_termination=True,
    )
    assert after_payslip.is_after_termination is True
    assert after_payslip.summe_brutto == 0.0
    assert after_payslip.summe_netto == 0.0
    assert after_payslip.jahressummen == exit_payslip.jahressummen


def test_json_serialization_all_sections():
    salary = SalaryInput(
        gross_monthly=4_678.86,
        bundesland=Bundesland.WIEN,
        gehaltsmodell=Gehaltsmodell.ALL_IN,
        gehaltsanpassungen=[
            SalaryAdjustment(effective_month=7, new_gross_monthly=4_807.53, bezeichnung="Erhöhung Juli")
        ],
    )
    term_input = TerminationInput(
        eintrittsdatum=date(2023, 6, 5),
        stichtag=date(2026, 10, 31),
        kuendigungsart=Kuendigungsart.EINVERNEHMLICHE_LOESUNG,
        already_paid_uz_brutto=4_678.86,
        include_urlaubsersatzleistung=False,
    )

    for section in GehaltSection:
        raw = export_section_json(section, salary, term_input, payslip_month=10)
        parsed = json.loads(raw)
        assert parsed["section"] == section.value
        assert "salaryInput" in parsed
        assert "exportedAt" in parsed


def test_edge_cases_rounding_leap_vacation_and_invalid_dates():
    # Ties away from zero (matching Swift .toNearestOrAwayFromZero, unlike Python round())
    assert round_cents(1.045) == 1.05
    assert round_cents(1.055) == 1.06
    assert round_cents(-1.045) == -1.05
    assert round_cents(-0.0001) == 0.0

    # Feb 29 entry date in non-leap exit year
    salary = SalaryInput(gross_monthly=3_500.0, bundesland=Bundesland.WIEN)
    leap_entry = TerminationInput(
        eintrittsdatum=date(2024, 2, 29),
        stichtag=date(2026, 6, 30),
        urlaubsjahr_modus=UrlaubsjahrModus.EINTRITTSDATUM,
        include_urlaubsersatzleistung=True,
    )
    term = calc.calculate_termination(salary, leap_entry)
    assert term.is_valid_date_range is True
    assert term.uel is not None
    assert term.uel.aliquote_tage_laufendes_jahr > 0.0

    # Invalid date range (stichtag < eintrittsdatum)
    invalid = TerminationInput(eintrittsdatum=date(2026, 7, 1), stichtag=date(2026, 6, 30))
    bad_term = calc.calculate_termination(salary, invalid)
    assert bad_term.is_valid_date_range is False
    assert bad_term.endabrechnung_netto == 0.0
    assert len(bad_term.hinweise) == 1


def test_termination_input_date_parsing():
    # Supports DD.MM.YYYY, YYYY-MM-DD, and ISO-8601 UTC/offset datetimes (converted to Vienna date)
    parsed_at = TerminationInput(eintrittsdatum="01.01.2025", stichtag="2026-06-30T22:30:00Z")
    assert parsed_at.eintrittsdatum == date(2025, 1, 1)
    assert parsed_at.stichtag == date(2026, 7, 1)

    parsed_iso = TerminationInput(eintrittsdatum="2025-03-15", stichtag="2026-10-31T00:00:00+01:00")
    assert parsed_iso.eintrittsdatum == date(2025, 3, 15)
    assert parsed_iso.stichtag == date(2026, 10, 31)
