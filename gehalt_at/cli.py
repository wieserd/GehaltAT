"""Command-line interface for GehaltAT 2026 (1:1 port of GehaltATCLI.swift)."""

from __future__ import annotations

import json
import sys
from dataclasses import dataclass
from datetime import date, datetime
from enum import Enum
from pathlib import Path
from typing import Sequence

from gehalt_at.calculator import AustrianPayrollCalculator
from gehalt_at.formatting import (
    format_days,
    format_eur,
    format_pct,
    format_short_date,
    format_signed_eur,
    format_signed_if_negative,
    month_name,
)
from gehalt_at.models import (
    AliquotierungBasis,
    AnnualPayrollResult,
    Bundesland,
    Gehaltsmodell,
    Kuendigungsart,
    MonthlyPayslipResult,
    PendlerpauschaleTyp,
    SalaryAdjustment,
    SalaryInput,
    SZBemessungsModus,
    TerminationInput,
    TerminationResult,
    UrlaubsjahrModus,
    Urlaubsmodell,
)
from gehalt_at.pdf_exporter import render_payslip_pdf


class CLIMode(str, Enum):
    GEHALTSZETTEL = "gehaltszettel"
    BRUTTO_NETTO = "brutto-netto"
    KUENDIGUNG = "kuendigung"
    ALLE = "alle"


class CLIError(Exception):
    """CLI argument parsing or execution error."""


@dataclass
class ParsedCLI:
    mode: CLIMode
    salary_input: SalaryInput
    termination_input: TerminationInput
    month: int
    year: int
    consider_termination: bool
    pdf_path: str | None
    json_output: bool = False


def _parse_double(raw: str, flag: str) -> float:
    normalized = raw.replace(",", ".")
    try:
        return float(normalized)
    except ValueError as exc:
        raise CLIError(f"Ungültige Zahl für {flag}: '{raw}'") from exc


def _parse_int(raw: str, flag: str) -> int:
    try:
        return int(raw)
    except ValueError as exc:
        raise CLIError(f"Ungültige Ganzzahl für {flag}: '{raw}'") from exc


def _parse_date(raw: str, flag: str) -> date:
    for fmt in ("%Y-%m-%d", "%d.%m.%Y"):
        try:
            return datetime.strptime(raw.strip(), fmt).date()
        except ValueError:
            continue
    raise CLIError(f"Ungültiges Datum für {flag}: '{raw}' (erwartet YYYY-MM-DD oder DD.MM.YYYY)")


def _parse_bundesland(raw: str) -> Bundesland:
    mapping = {
        "wien": Bundesland.WIEN,
        "w": Bundesland.WIEN,
        "noe": Bundesland.NIEDEROESTERREICH,
        "nö": Bundesland.NIEDEROESTERREICH,
        "niederoesterreich": Bundesland.NIEDEROESTERREICH,
        "niederösterreich": Bundesland.NIEDEROESTERREICH,
        "ooe": Bundesland.OBEROESTERREICH,
        "oö": Bundesland.OBEROESTERREICH,
        "oberoesterreich": Bundesland.OBEROESTERREICH,
        "oberösterreich": Bundesland.OBEROESTERREICH,
        "stmk": Bundesland.STEIERMARK,
        "steiermark": Bundesland.STEIERMARK,
        "tirol": Bundesland.TIROL,
        "t": Bundesland.TIROL,
        "ktn": Bundesland.KAERNTEN,
        "kaernten": Bundesland.KAERNTEN,
        "kärnten": Bundesland.KAERNTEN,
        "sbg": Bundesland.SALZBURG,
        "salzburg": Bundesland.SALZBURG,
        "vbg": Bundesland.VORARLBERG,
        "vorarlberg": Bundesland.VORARLBERG,
        "bgld": Bundesland.BURGENLAND,
        "burgenland": Bundesland.BURGENLAND,
    }
    res = mapping.get(raw.lower())
    if res is None:
        raise CLIError(f"Unbekanntes Bundesland: '{raw}'")
    return res


def _parse_pendler(raw: str) -> PendlerpauschaleTyp:
    mapping = {
        "keine": PendlerpauschaleTyp.KEINE,
        "none": PendlerpauschaleTyp.KEINE,
        "klein20": PendlerpauschaleTyp.KLEIN_20_BIS_40,
        "klein20bis40": PendlerpauschaleTyp.KLEIN_20_BIS_40,
        "klein40": PendlerpauschaleTyp.KLEIN_40_BIS_60,
        "klein40bis60": PendlerpauschaleTyp.KLEIN_40_BIS_60,
        "klein60": PendlerpauschaleTyp.KLEIN_UEBER_60,
        "kleinueber60": PendlerpauschaleTyp.KLEIN_UEBER_60,
        "gross2": PendlerpauschaleTyp.GROSS_2_BIS_20,
        "groß2": PendlerpauschaleTyp.GROSS_2_BIS_20,
        "gross2bis20": PendlerpauschaleTyp.GROSS_2_BIS_20,
        "gross20": PendlerpauschaleTyp.GROSS_20_BIS_40,
        "groß20": PendlerpauschaleTyp.GROSS_20_BIS_40,
        "gross20bis40": PendlerpauschaleTyp.GROSS_20_BIS_40,
        "gross40": PendlerpauschaleTyp.GROSS_40_BIS_60,
        "groß40": PendlerpauschaleTyp.GROSS_40_BIS_60,
        "gross40bis60": PendlerpauschaleTyp.GROSS_40_BIS_60,
        "gross60": PendlerpauschaleTyp.GROSS_UEBER_60,
        "groß60": PendlerpauschaleTyp.GROSS_UEBER_60,
        "grossueber60": PendlerpauschaleTyp.GROSS_UEBER_60,
    }
    res = mapping.get(raw.lower())
    if res is None:
        raise CLIError(f"Unbekanntes Pendlerpauschale: '{raw}'")
    return res


def _parse_adjustment(raw: str) -> SalaryAdjustment:
    parts = raw.split(":")
    if len(parts) < 2 or len(parts) > 4:
        raise CLIError(
            f"Ungültiges Format für --anpassung: '{raw}' (erwartet Monat:Brutto[:UEP[:Bezeichnung]])"
        )
    month = _parse_int(parts[0], "--anpassung (Monat)")
    gross = _parse_double(parts[1], "--anpassung (Brutto)")
    uep = _parse_double(parts[2], "--anpassung (UEP)") if (len(parts) >= 3 and parts[2]) else None
    label = parts[3] if (len(parts) >= 4 and parts[3]) else "Gehaltsanpassung"
    return SalaryAdjustment(
        effective_month=month,
        new_gross_monthly=gross,
        new_ueberstundenpauschale=uep,
        bezeichnung=label,
    )


def parse_arguments(args: Sequence[str]) -> ParsedCLI:
    salary = SalaryInput()
    termination = TerminationInput(
        eintrittsdatum=date(2025, 1, 1),
        stichtag=date(2026, 6, 30),
    )

    explicit_mode: CLIMode | None = None
    explicit_modell = False
    explicit_month: int | None = None
    explicit_year: int | None = None
    consider_termination = False
    pdf_path: str | None = None
    json_output = False

    idx = 0

    def next_value(flag: str) -> str:
        nonlocal idx
        idx += 1
        if idx >= len(args):
            raise CLIError(f"Fehlender Wert nach {flag}")
        return args[idx]

    while idx < len(args):
        flag = args[idx]
        if flag == "--mode":
            val = next_value(flag).lower()
            try:
                explicit_mode = CLIMode(val)
            except ValueError as exc:
                raise CLIError(
                    f"Unbekannter Modus '{val}' (erlaubt: gehaltszettel, brutto-netto, kuendigung, alle)"
                ) from exc
        elif flag == "--brutto":
            salary.gross_monthly = _parse_double(next_value(flag), flag)
        elif flag == "--modell":
            explicit_modell = True
            val = next_value(flag).lower()
            if val in ("normal", "grundgehalt"):
                salary.gehaltsmodell = Gehaltsmodell.NORMAL
            elif val in ("uep", "üp", "ueberstundenpauschale"):
                salary.gehaltsmodell = Gehaltsmodell.UEBERSTUNDENPAUSCHALE
            elif val in ("allin", "all-in"):
                salary.gehaltsmodell = Gehaltsmodell.ALL_IN
            else:
                raise CLIError(f"Unbekanntes Modell '{val}' (normal, uep, allin)")
        elif flag == "--uep":
            salary.ueberstundenpauschale_monat = _parse_double(next_value(flag), flag)
            if not explicit_modell:
                salary.gehaltsmodell = Gehaltsmodell.UEBERSTUNDENPAUSCHALE
        elif flag == "--allin-grundgehalt":
            salary.all_in_grundgehalt_monat = _parse_double(next_value(flag), flag)
            if not explicit_modell:
                salary.gehaltsmodell = Gehaltsmodell.ALL_IN
        elif flag == "--ueberstunden":
            salary.pauschalierte_ueberstunden = _parse_double(next_value(flag), flag)
        elif flag == "--teiler":
            salary.ueberstunden_teiler = _parse_double(next_value(flag), flag)
        elif flag == "--no-auto-68":
            salary.auto_extract_paragraph68_abs2 = False
        elif flag == "--uep-in-sz":
            salary.uep_in_sonderzahlungen = True
        elif flag == "--bundesland":
            salary.bundesland = _parse_bundesland(next_value(flag))
        elif flag == "--zulagen68":
            salary.zulagen_zuschlaege68_manuell_monat = _parse_double(next_value(flag), flag)
        elif flag == "--steuerfrei26":
            salary.steuerfrei26_monat = _parse_double(next_value(flag), flag)
        elif flag == "--steuerfrei3":
            salary.steuerfrei3_und124_monat = _parse_double(next_value(flag), flag)
        elif flag == "--steuerfrei3-sv":
            salary.steuerfrei3_und124_sv_pflichtig = True
        elif flag == "--bezuege67-38":
            salary.bezuege67_abs3_bis8_jahr = _parse_double(next_value(flag), flag)
        elif flag == "--sachbezug":
            salary.sachbezug_monthly = _parse_double(next_value(flag), flag)
        elif flag == "--pendler":
            salary.pendlerpauschale = _parse_pendler(next_value(flag))
        elif flag == "--pendler-km":
            salary.pendler_km = _parse_int(next_value(flag), flag)
        elif flag == "--kinder-u18":
            salary.kinder_unter18 = _parse_int(next_value(flag), flag)
        elif flag == "--kinder-ab18":
            salary.kinder_ab18 = _parse_int(next_value(flag), flag)
        elif flag == "--fb-halb":
            salary.familienbonus_halb = True
        elif flag == "--avab":
            salary.alleinverdiener_oder_erzieher = True
        elif flag == "--uz-monat":
            salary.uz_payout_month = _parse_int(next_value(flag), flag)
        elif flag == "--wr-monat":
            salary.wr_payout_month = _parse_int(next_value(flag), flag)
        elif flag == "--uz-brutto":
            salary.custom_uz_brutto = _parse_double(next_value(flag), flag)
        elif flag == "--wr-brutto":
            salary.custom_wr_brutto = _parse_double(next_value(flag), flag)
        elif flag == "--bonus":
            salary.extra_bonus_brutto = _parse_double(next_value(flag), flag)
        elif flag == "--anpassung":
            salary.gehaltsanpassungen.append(_parse_adjustment(next_value(flag)))
        elif flag == "--sz-modus":
            val = next_value(flag).lower()
            if val in ("faelligkeit", "fälligkeit", "faelligkeitsprinzip"):
                salary.sz_bemessungs_modus = SZBemessungsModus.FAELLIGKEITSPRINZIP
            elif val in ("misch", "mischberechnung"):
                salary.sz_bemessungs_modus = SZBemessungsModus.MISCHBERECHNUNG
            else:
                raise CLIError(f"Unbekannter SZ-Modus '{val}' (faelligkeit, misch)")
        elif flag == "--eintritt":
            termination.eintrittsdatum = _parse_date(next_value(flag), flag)
        elif flag == "--austritt":
            termination.stichtag = _parse_date(next_value(flag), flag)
            consider_termination = True
        elif flag == "--kuendigungsart":
            val = next_value(flag).lower()
            if val in ("dn", "dienstnehmer"):
                termination.kuendigungsart = Kuendigungsart.DIENSTNEHMER_KUENDIGUNG
            elif val in ("dg", "dienstgeber"):
                termination.kuendigungsart = Kuendigungsart.DIENSTGEBER_KUENDIGUNG
            elif val == "einvernehmlich":
                termination.kuendigungsart = Kuendigungsart.EINVERNEHMLICHE_LOESUNG
            elif val == "entlassung":
                termination.kuendigungsart = Kuendigungsart.BEGRUENDETE_ENTLASSUNG
            else:
                raise CLIError(
                    f"Unbekannte Kündigungsart '{val}' (dn, dg, einvernehmlich, entlassung)"
                )
        elif flag == "--aliquot":
            val = next_value(flag).lower()
            if val == "kalendertage":
                termination.aliquotierung_basis = AliquotierungBasis.KALENDERTAGE
            elif val in ("zwoelftel", "zwölftel", "monate"):
                termination.aliquotierung_basis = AliquotierungBasis.MONATE_ZWOELFTEL
            else:
                raise CLIError(f"Unbekannte Aliquotierung '{val}' (kalendertage, zwoelftel)")
        elif flag == "--erhalten-uz":
            termination.already_paid_uz_brutto = _parse_double(next_value(flag), flag)
        elif flag == "--erhalten-wr":
            termination.already_paid_wr_brutto = _parse_double(next_value(flag), flag)
        elif flag == "--no-uel":
            termination.include_urlaubsersatzleistung = False
        elif flag == "--urlaubsmodell":
            val = next_value(flag).lower()
            if val in ("at25", "25"):
                termination.urlaubsmodell = Urlaubsmodell.ARBEITSTAGE_25
            elif val in ("wt30", "30"):
                termination.urlaubsmodell = Urlaubsmodell.WERKTAGE_30
            else:
                raise CLIError(f"Unbekanntes Urlaubsmodell '{val}' (at25, wt30)")
        elif flag == "--urlaubsjahr":
            val = next_value(flag).lower()
            if val in ("eintritt", "eintrittsdatum"):
                termination.urlaubsjahr_modus = UrlaubsjahrModus.EINTRITTSDATUM
            elif val == "kalenderjahr":
                termination.urlaubsjahr_modus = UrlaubsjahrModus.KALENDERJAHR
            else:
                raise CLIError(f"Unbekannter Urlaubsjahr-Modus '{val}' (eintritt, kalenderjahr)")
        elif flag == "--urlaub-konsumiert":
            termination.konsumierte_urlaubstage = _parse_double(next_value(flag), flag)
        elif flag == "--alturlaub":
            termination.alturlaub_tage = _parse_double(next_value(flag), flag)
        elif flag == "--monat":
            explicit_month = min(12, max(1, _parse_int(next_value(flag), flag)))
        elif flag == "--jahr":
            explicit_year = _parse_int(next_value(flag), flag)
        elif flag == "--pdf":
            pdf_path = next_value(flag)
        elif flag == "--json":
            json_output = True
        else:
            raise CLIError(f"Unbekannter Parameter: '{flag}'")
        idx += 1

    exit_year = termination.stichtag.year
    exit_month = termination.stichtag.month
    final_year = explicit_year if explicit_year is not None else (exit_year if consider_termination else 2026)
    final_month = explicit_month if explicit_month is not None else (exit_month if consider_termination else 6)
    final_mode = explicit_mode if explicit_mode is not None else (
        CLIMode.ALLE if consider_termination else CLIMode.GEHALTSZETTEL
    )

    return ParsedCLI(
        mode=final_mode,
        salary_input=salary,
        termination_input=termination,
        month=final_month,
        year=final_year,
        consider_termination=consider_termination,
        pdf_path=pdf_path,
        json_output=json_output,
    )


def _row(label: str, value: str) -> str:
    padded_label = label.ljust(42)
    padded_value = value.rjust(18)
    return f"  {padded_label} {padded_value}"


def _header(title: str) -> str:
    bar = "=" * 64
    return f"{bar}\n  {title}\n{bar}"


def _subheader(title: str) -> str:
    dashes = "-" * max(4, 58 - len(title))
    return f"\n--- {title} {dashes}"


def format_gehaltszettel_text(p: MonthlyPayslipResult, salary: SalaryInput) -> str:
    m_title = f"{month_name(p.month)} {p.year}"
    title = f"GEHALTSZETTEL {m_title} ({salary.bundesland.display_name}, {salary.gehaltsmodell.display_name})"
    if p.is_termination_month and p.termination_date is not None:
        title += f" · ENDABRECHNUNG per {format_short_date(p.termination_date)}"

    lines = [_header(title)]
    if p.is_after_termination:
        lines.append("  Hinweis: Monat liegt nach dem Austrittsdatum. Keine laufende Abrechnung.")
    else:
        lines.append(_subheader("Bezüge (Brutto)"))
        lines.append(_row("Gehalt (brutto)", format_eur(p.gehalt_brutto)))
        if (
            p.uest_pauschale_grundlohn > 0
            or p.uest_pauschale_zuschlag_pflichtig > 0
            or salary.gehaltsmodell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE
        ):
            lines.append(_row("ÜStd.Pauschale Grdl.", format_eur(p.uest_pauschale_grundlohn)))
            lines.append(_row("ÜStd.Pauschale ZS pfl.", format_eur(p.uest_pauschale_zuschlag_pflichtig)))
            if p.uest_pauschale_zuschlag_frei > 0:
                lines.append(
                    _row(
                        "ÜStd.Pauschale ZS frei (§ 68 Abs. 2)",
                        format_eur(p.uest_pauschale_zuschlag_frei),
                    )
                )
        if p.all_in_ueberzahlung > 0:
            lines.append(_row("All-In Überzahlung", format_eur(p.all_in_ueberzahlung)))
        if p.zulagen68_manuell != 0:
            lines.append(_row("Zulagen, Zuschläge § 68 EStG", format_eur(p.zulagen68_manuell)))
        if p.steuerfrei26 != 0:
            lines.append(_row("Steuerfrei § 26 EStG", format_eur(p.steuerfrei26)))
        if p.steuerfrei3_und124 != 0:
            lines.append(_row("Steuerfrei § 3 und § 124 EStG", format_eur(p.steuerfrei3_und124)))
        lines.append(_row("Urlaubszuschuss", format_signed_if_negative(p.urlaubszuschuss)))
        if p.weihnachtsremuneration != 0:
            lines.append(
                _row("Weihnachtsremuneration", format_signed_if_negative(p.weihnachtsremuneration))
            )
        if p.extra_bonus != 0:
            lines.append(_row("Prämie / Bonus", format_eur(p.extra_bonus)))
        if p.urlaubsersatzleistung != 0:
            lines.append(_row("Urlaubsersatzleistung", format_eur(p.urlaubsersatzleistung)))
        lines.append(_row("Summe brutto", format_eur(p.summe_brutto)))

        lines.append(_subheader("Abzüge"))
        lines.append(_row("SV-Beitrag lfd.", format_eur(p.sv_beitrag_laufend)))
        lines.append(_row("SV Beitrag SZ", format_eur(p.sv_beitrag_sz)))
        lines.append(
            _row("SV Beitrag SZ Vormonate", format_signed_if_negative(p.sv_beitrag_sz_vormonate))
        )
        lines.append(_row("LSt-Beitrag lfd.", format_eur(p.lst_beitrag_laufend)))
        if p.lst_beitrag_sz != 0:
            lines.append(_row("LSt Beitrag SZ", format_eur(p.lst_beitrag_sz)))
        lines.append(
            _row("LSt Beitrag SZ Vormonate", format_signed_if_negative(p.lst_beitrag_sz_vormonate))
        )
        lines.append(_row("Summe gesetzliche Abzüge", format_eur(p.summe_gesetzliche_abzuege)))

        lines.append(_subheader("Auszahlung"))
        lines.append(_row("Summe netto", format_eur(p.summe_netto)))

        lines.append(_subheader("Betriebliche Vorsorge & Urlaub"))
        lines.append(_row("BV Beitrag", format_eur(p.bv_beitrag_monat)))
        lines.append(_row("BV Beitrag Vormonate", format_eur(p.bv_beitrag_vormonate)))
        lines.append(_row("Aliquoter Resturlaub", f"{format_days(p.aliquoter_resturlaub_tage)} Tage"))

    j = p.jahressummen
    lines.append(_subheader(f"Jahressummen (kumuliert bis {m_title})"))
    lines.append(_row("Bezüge ohne § 26 EStG / Entgelt", format_eur(j.bezuege_ohne26_entgelt)))
    lines.append(_row("Zulagen, Zuschläge § 68 EStG", format_eur(j.zulagen_zuschlaege68)))
    lines.append(_row("Steuerfrei § 26 EStG", format_eur(j.steuerfrei26)))
    lines.append(_row("Steuerfrei § 3 und § 124 EStG", format_eur(j.steuerfrei3_und124)))
    lines.append(_row("SV-Beitrag lfd.", format_eur(j.sv_beitrag_laufend)))
    lines.append(_row("LSt-Beitrag lfd.", format_eur(j.lst_beitrag_laufend)))
    lines.append(_row("Bezüge § 67 (1, 2) EStG", format_eur(j.bezuege67_abs1_und2)))
    lines.append(_row("Jahressechstel", format_eur(j.jahressechstel)))
    lines.append(_row("Überhang § 67 (1, 2) EStG", format_eur(j.ueberhang67_abs1_und2)))
    lines.append(_row("Bezüge § 67 (3-8) EStG", format_eur(j.bezuege67_abs3_bis8)))
    lines.append(_row("SV Beitrag SZ", format_eur(j.sv_beitrag_sz)))
    lines.append(_row("LSt Beitrag SZ", format_eur(j.lst_beitrag_sz)))
    return "\n".join(lines)


def format_brutto_netto_text(res: AnnualPayrollResult, salary: SalaryInput) -> str:
    m = res.monthly
    sz = res.sonderzahlungen
    lines = [_header(f"BRUTTO-NETTO JAHRESÜBERSICHT 2026 ({salary.bundesland.display_name})")]

    lines.append(_subheader("Laufend & Sonderzahlungen (Brutto / Netto)"))
    lines.append(_row("Monat (Jän) Brutto / Netto", f"{format_eur(m.gross_cash)} / {format_eur(m.netto)}"))
    if res.has_mid_year_adjustments and res.monthly_breakdown:
        dec = res.monthly_breakdown[-1]
        lines.append(
            _row("Monat (Dez) Brutto / Netto", f"{format_eur(dec.gross_cash)} / {format_eur(dec.netto)}")
        )
    lines.append(
        _row(
            "13. Gehalt (UZ) Brutto / Netto",
            f"{format_eur(sz.urlaubszuschuss.gross)} / {format_eur(sz.urlaubszuschuss.netto)}",
        )
    )
    lines.append(
        _row(
            "14. Gehalt (WR) Brutto / Netto",
            f"{format_eur(sz.weihnachtsremuneration.gross)} / {format_eur(sz.weihnachtsremuneration.netto)}",
        )
    )

    lines.append(_subheader("Jahressummen"))
    lines.append(_row("Jahresbrutto gesamt", format_eur(res.annual_gross_cash)))
    lines.append(_row("Sozialversicherung gesamt", f"-{format_eur(res.annual_sv)}"))
    lines.append(_row("Lohnsteuer gesamt", f"-{format_eur(res.annual_lohnsteuer)}"))
    if res.estimated_anv_refund > 0:
        lines.append(_row("Geschätzte ANV-Steuergutschrift", f"+{format_eur(res.estimated_anv_refund)}"))
    lines.append(_row("Endbetrag Jahresnetto", format_eur(res.annual_netto)))
    return "\n".join(lines)


def format_kuendigung_text(t: TerminationResult) -> str:
    lines = [_header("KÜNDIGUNG ZUM STICHTAG – ENDABRECHNUNG")]
    if not t.is_valid_date_range:
        lines.append("  Fehler: Austrittsdatum liegt vor Eintrittsdatum.")
        return "\n".join(lines)

    lines.append(_subheader("Aliquotierung & Positionen"))
    lines.append(
        _row(
            "Kalendertage im Austrittsjahr",
            f"{t.days_employed_in_year} / {t.days_in_year} ({format_pct(t.aliquot_factor)})",
        )
    )
    lines.append(
        _row(
            f"Austrittsmonat ({t.exit_month_worked_days}/{t.exit_month_total_days} Tage) Brutto",
            format_eur(t.exit_month_gross),
        )
    )
    lines.append(_row("Austrittsmonat Netto", format_eur(t.exit_month_netto)))
    lines.append(
        _row(
            "13. Gehalt Anspruch Brutto / Netto",
            f"{format_eur(t.uz_anspruch_brutto)} / {format_eur(t.uz_anspruch_netto)}",
        )
    )
    lines.append(
        _row(
            "14. Gehalt Anspruch Brutto / Netto",
            f"{format_eur(t.wr_anspruch_brutto)} / {format_eur(t.wr_anspruch_netto)}",
        )
    )
    lines.append(_row("SZ Anspruch Netto (Soll)", format_eur(t.sz_claim_netto_total)))
    lines.append(_row("SZ bereits erhalten Netto (Ist)", format_eur(t.sz_paid_netto_total)))
    lines.append(_row("Sonderzahlungs-Differenz Netto", format_signed_eur(t.sz_differenz_netto)))
    if t.uel is not None:
        lines.append(
            _row(
                f"Urlaubsersatzleistung ({format_days(t.uel.gesamt_offene_tage)} T.) Brutto",
                format_eur(t.uel.total_brutto),
            )
        )
        lines.append(_row("Urlaubsersatzleistung Netto", format_eur(t.uel.netto_total)))
        lines.append(
            _row(
                "SV-Verlängerung",
                f"+{t.uel.sv_verlaengerung_kalendertage} Tage (bis {format_short_date(t.uel.sv_ende_datum)})",
            )
        )

    lines.append(_subheader("Sozialversicherung gesamt – Aufschlüsselung"))
    lines.append(_row("SV laufend (Austrittsmonat)", f"-{format_eur(t.exit_month_sv)}"))
    lines.append(_row("SV Sonderzahlungen (Differenz)", format_signed_eur(-t.sz_differenz_sv)))
    if t.uel is not None and t.uel.sv_total > 0:
        lines.append(_row("SV UEL (lfd. + SZ)", f"-{format_eur(t.uel.sv_total)}"))
    lines.append(_row("Sozialversicherung gesamt", f"-{format_eur(t.endabrechnung_sv)}"))

    lines.append(_subheader("Lohnsteuer gesamt – Aufschlüsselung"))
    lines.append(_row("LSt laufend (Austrittsmonat)", f"-{format_eur(t.exit_month_lst)}"))
    lines.append(
        _row("LSt SZ § 67 (1) begünstigt (Diff)", format_signed_eur(-t.sz_diff_lst_beguenstigt))
    )
    lines.append(
        _row("LSt Kontrollsechstel-Überhang (Diff)", format_signed_eur(-t.sz_diff_lst_ueberhang))
    )
    if t.uel is not None and t.uel.lohnsteuer_total > 0:
        lines.append(_row("LSt UEL (lfd. + SZ)", f"-{format_eur(t.uel.lohnsteuer_total)}"))
    lines.append(_row("Lohnsteuer gesamt", f"-{format_eur(t.endabrechnung_lst)}"))

    lines.append(_subheader("Endergebnis"))
    lines.append(_row("Endabrechnung Brutto gesamt", format_eur(t.endabrechnung_brutto)))
    lines.append(_row("Endbetrag Netto (Endabrechnung)", format_eur(t.endabrechnung_netto)))
    return "\n".join(lines)


HELP_TEXT = """gehalt-at — Österreichischer Gehalts-, Endabrechnungs- & Gehaltszettel-Rechner (2026)

AUFRUF:
  gehalt-at [Optionen]

WICHTIGSTE OPTIONEN:
  --mode <gehaltszettel|brutto-netto|kuendigung|alle>
  --monat <1..12>                     Abrechnungsmonat (Standard: 6 bzw. Austrittsmonat)
  --jahr <JJJJ>                       Abrechnungsjahr (Standard: 2026)
  --pdf <Pfad.pdf>                    Gehaltszettel zusätzlich als DIN-A4 PDF speichern
  --json                              Ergebnisse strukturiert als JSON ausgeben

  --brutto <Betrag>                   Grundgehalt brutto/Monat (Standard: 3500)
  --modell <normal|uep|allin>         Gehaltsmodell
  --uep <Betrag>                      Überstundenpauschale €/Monat (aktiviert uep)
  --allin-grundgehalt <Betrag>        KV-Grundgehalt bei All-In (aktiviert allin)
  --ueberstunden <Std>                Pauschalierte/geleistete ÜStd./Mo (für § 68 Abs. 2)
  --teiler <Zahl>                     Überstundenteiler (Standard: 167)
  --no-auto-68                        Keine automatische § 68 Abs. 2 Herausrechnung
  --uep-in-sz                         ÜP auch in 13./14. Gehalt einrechnen
  --bundesland <wien|noe|ooe|stmk|tirol|ktn|sbg|vbg|bgld>

  --zulagen68 <Betrag>                Manuelle § 68 Zulagen €/Monat (SFN/SEG)
  --steuerfrei26 <Betrag>             Steuerfrei § 26 €/Monat (Diäten, km-Geld)
  --steuerfrei3 <Betrag>              Steuerfrei § 3 / § 124 €/Monat
  --steuerfrei3-sv                    § 3 / § 124 ist SV-pflichtig (z.B. Mitarbeiterprämie)
  --bezuege67-38 <Betrag>             Bezüge § 67 (3-8) €/Jahr
  --sachbezug <Betrag>                Sachbezug €/Monat
  --pendler <keine|klein20|klein40|klein60|gross2|gross20|gross40|gross60>
  --pendler-km <km>                   Einfache Fahrtstrecke für Pendlereuro (6 €/km)
  --kinder-u18 <Anz>                  Familienbonus Plus Kinder < 18
  --kinder-ab18 <Anz>                 Familienbonus Plus Kinder >= 18
  --fb-halb / --avab                  Halber Familienbonus / AVAB-AEAB

  --anpassung <Monat:Brutto[:UEP[:Name]]>  Unterjährige Gehaltsanpassung (mehrfach möglich)
  --sz-modus <faelligkeit|misch>      13./14. Bemessung bei unterjähriger Anpassung
  --uz-monat <1..12> / --wr-monat <1..12>
  --uz-brutto <B> / --wr-brutto <B> / --bonus <B>

  --eintritt <YYYY-MM-DD|DD.MM.YYYY>  Eintrittsdatum
  --austritt <YYYY-MM-DD|DD.MM.YYYY>  Austrittsdatum (aktiviert Endabrechnung)
  --kuendigungsart <dn|dg|einvernehmlich|entlassung>
  --aliquot <kalendertage|zwoelftel>
  --erhalten-uz <B> / --erhalten-wr <B>
  --no-uel                            Keine Urlaubsersatzleistung
  --urlaubsmodell <at25|wt30>         25 AT (Teiler 22) oder 30 WT (Teiler 26)
  --urlaubsjahr <eintritt|kalenderjahr>
  --urlaub-konsumiert <Tage>          Verbrauchte Urlaubstage im laufenden Urlaubsjahr
  --alturlaub <Tage>                  Resturlaub aus Vorjahren

BEISPIEL:
  gehalt-at --brutto 3500 --uep 600 --ueberstunden 10 --bundesland wien \\
    --eintritt 2025-01-01 --austritt 2026-06-30 --erhalten-uz 3500 \\
    --urlaub-konsumiert 5 --pdf ~/Desktop/Gehaltszettel_Juni_2026.pdf"""


def run_cli(cfg: ParsedCLI) -> str:
    calc = AustrianPayrollCalculator()
    annual = calc.calculate_annual_payroll(cfg.salary_input)
    term = calc.calculate_termination(cfg.salary_input, cfg.termination_input)
    payslip = calc.calculate_monthly_payslip(
        salary_input=cfg.salary_input,
        termination_input=cfg.termination_input,
        year=cfg.year,
        month=cfg.month,
        consider_termination=cfg.consider_termination,
    )

    if cfg.json_output:
        payload: dict[str, object] = {
            "salaryInput": cfg.salary_input.model_dump(mode="json", by_alias=True),
            "payslipResult": payslip.model_dump(mode="json", by_alias=True),
        }
        if cfg.mode in (CLIMode.BRUTTO_NETTO, CLIMode.ALLE):
            payload["annualResult"] = annual.model_dump(mode="json", by_alias=True)
        if cfg.mode in (CLIMode.KUENDIGUNG, CLIMode.ALLE):
            payload["terminationInput"] = cfg.termination_input.model_dump(mode="json", by_alias=True)
            payload["terminationResult"] = term.model_dump(mode="json", by_alias=True)
        output = json.dumps(payload, indent=2, sort_keys=True, ensure_ascii=False)
    else:
        chunks: list[str] = []
        if cfg.mode == CLIMode.GEHALTSZETTEL:
            chunks.append(format_gehaltszettel_text(payslip, cfg.salary_input))
        elif cfg.mode == CLIMode.BRUTTO_NETTO:
            chunks.append(format_brutto_netto_text(annual, cfg.salary_input))
        elif cfg.mode == CLIMode.KUENDIGUNG:
            chunks.append(format_kuendigung_text(term))
        else:
            if cfg.consider_termination:
                chunks.append(format_gehaltszettel_text(payslip, cfg.salary_input))
                chunks.append("")
                chunks.append(format_kuendigung_text(term))
            else:
                chunks.append(format_brutto_netto_text(annual, cfg.salary_input))
                chunks.append("")
                chunks.append(format_gehaltszettel_text(payslip, cfg.salary_input))
        output = "\n".join(chunks)

    if cfg.pdf_path:
        pdf_bytes = render_payslip_pdf(payslip=payslip, salary_input=cfg.salary_input)
        target = Path(cfg.pdf_path).expanduser()
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(pdf_bytes)
        if not cfg.json_output:
            output += f"\n\nPDF erfolgreich erstellt: {target} ({len(pdf_bytes)} Bytes)"

    return output


def main(argv: Sequence[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if "--help" in args or "-h" in args:
        print(HELP_TEXT)
        return 0

    try:
        cfg = parse_arguments(args)
        output = run_cli(cfg)
        print(output)
        return 0
    except CLIError as exc:
        print(f"Fehler: {exc}\n", file=sys.stderr)
        print(HELP_TEXT, file=sys.stderr)
        return 1
    except OSError as exc:
        print(f"Fehler beim Schreiben der Datei: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
