"""Data models and enums for Austrian payroll 2026 (1:1 port of Models.swift)."""

from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
from enum import Enum
from uuid import uuid4
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from pydantic import BaseModel, ConfigDict, Field, field_validator

from gehalt_at.tax_year_parameters import TaxYearParameters

try:
    VIENNA_TZ: ZoneInfo | timezone = ZoneInfo("Europe/Vienna")
except ZoneInfoNotFoundError:
    VIENNA_TZ = timezone(timedelta(hours=1))


def _parse_date_value(v: date | datetime | str) -> date:
    if isinstance(v, datetime):
        if v.tzinfo is not None:
            return v.astimezone(VIENNA_TZ).date()
        return v.date()
    if isinstance(v, date):
        return v
    if isinstance(v, str):
        s = v.strip()
        if "T" in s:
            # ISO-8601 datetime string (e.g. 2026-06-30T00:00:00Z or +02:00)
            iso = s.replace("Z", "+00:00")
            dt = datetime.fromisoformat(iso)
            if dt.tzinfo is not None:
                return dt.astimezone(VIENNA_TZ).date()
            return dt.date()
        for fmt in ("%Y-%m-%d", "%d.%m.%Y"):
            try:
                return datetime.strptime(s, fmt).date()
            except ValueError:
                continue
        raise ValueError(f"Ungültiges Datum: '{v}' (erwartet YYYY-MM-DD oder DD.MM.YYYY)")
    raise TypeError(f"Unsupported date type: {type(v)!r}")


class Bundesland(str, Enum):
    """Austrian federal states (Wien has an elevated Wohnbauförderungsbeitrag in 2026)."""

    WIEN = "wien"
    NIEDEROESTERREICH = "niederoesterreich"
    OBEROESTERREICH = "oberoesterreich"
    STEIERMARK = "steiermark"
    TIROL = "tirol"
    KAERNTEN = "kaernten"
    SALZBURG = "salzburg"
    VORARLBERG = "vorarlberg"
    BURGENLAND = "burgenland"

    @property
    def display_name(self) -> str:
        return {
            Bundesland.WIEN: "Wien",
            Bundesland.NIEDEROESTERREICH: "Niederösterreich",
            Bundesland.OBEROESTERREICH: "Oberösterreich",
            Bundesland.STEIERMARK: "Steiermark",
            Bundesland.TIROL: "Tirol",
            Bundesland.KAERNTEN: "Kärnten",
            Bundesland.SALZBURG: "Salzburg",
            Bundesland.VORARLBERG: "Vorarlberg",
            Bundesland.BURGENLAND: "Burgenland",
        }[self]

    @property
    def is_wien(self) -> bool:
        return self == Bundesland.WIEN


class Gehaltsmodell(str, Enum):
    """Austrian salary agreement models (Grundgehalt, Überstundenpauschale, All-In)."""

    NORMAL = "normal"
    UEBERSTUNDENPAUSCHALE = "ueberstundenpauschale"
    ALL_IN = "allIn"

    @property
    def display_name(self) -> str:
        return {
            Gehaltsmodell.NORMAL: "Grundgehalt",
            Gehaltsmodell.UEBERSTUNDENPAUSCHALE: "Überstundenpauschale",
            Gehaltsmodell.ALL_IN: "All-In-Vereinbarung",
        }[self]


class SZBemessungsModus(str, Enum):
    """Valuation rule for 13th and 14th salary when mid-year salary adjustments occur."""

    FAELLIGKEITSPRINZIP = "faelligkeitsprinzip"
    MISCHBERECHNUNG = "mischberechnung"

    @property
    def display_name(self) -> str:
        return {
            SZBemessungsModus.FAELLIGKEITSPRINZIP: "Fälligkeitsprinzip (Gehalt im Auszahlungsmonat)",
            SZBemessungsModus.MISCHBERECHNUNG: "Mischberechnung (Jahresdurchschnitt)",
        }[self]


class PendlerpauschaleTyp(str, Enum):
    """Austrian commuter lump-sum allowance options (Pendlerpauschale)."""

    KEINE = "keine"
    KLEIN_20_BIS_40 = "klein20bis40"
    KLEIN_40_BIS_60 = "klein40bis60"
    KLEIN_UEBER_60 = "kleinUeber60"
    GROSS_2_BIS_20 = "gross2bis20"
    GROSS_20_BIS_40 = "gross20bis40"
    GROSS_40_BIS_60 = "gross40bis60"
    GROSS_UEBER_60 = "grossUeber60"

    @property
    def monthly_amount(self) -> float:
        return {
            PendlerpauschaleTyp.KEINE: 0.0,
            PendlerpauschaleTyp.KLEIN_20_BIS_40: 58.0,
            PendlerpauschaleTyp.KLEIN_40_BIS_60: 113.0,
            PendlerpauschaleTyp.KLEIN_UEBER_60: 168.0,
            PendlerpauschaleTyp.GROSS_2_BIS_20: 31.0,
            PendlerpauschaleTyp.GROSS_20_BIS_40: 123.0,
            PendlerpauschaleTyp.GROSS_40_BIS_60: 214.0,
            PendlerpauschaleTyp.GROSS_UEBER_60: 306.0,
        }[self]

    @property
    def annual_amount(self) -> float:
        return self.monthly_amount * 12.0

    @property
    def display_name(self) -> str:
        return {
            PendlerpauschaleTyp.KEINE: "Kein Pendlerpauschale",
            PendlerpauschaleTyp.KLEIN_20_BIS_40: "Klein (20–40 km) · 58 €/Mo",
            PendlerpauschaleTyp.KLEIN_40_BIS_60: "Klein (40–60 km) · 113 €/Mo",
            PendlerpauschaleTyp.KLEIN_UEBER_60: "Klein (> 60 km) · 168 €/Mo",
            PendlerpauschaleTyp.GROSS_2_BIS_20: "Groß (2–20 km) · 31 €/Mo",
            PendlerpauschaleTyp.GROSS_20_BIS_40: "Groß (20–40 km) · 123 €/Mo",
            PendlerpauschaleTyp.GROSS_40_BIS_60: "Groß (40–60 km) · 214 €/Mo",
            PendlerpauschaleTyp.GROSS_UEBER_60: "Groß (> 60 km) · 306 €/Mo",
        }[self]


class Kuendigungsart(str, Enum):
    """Employment termination types."""

    DIENSTNEHMER_KUENDIGUNG = "dienstnehmerKuendigung"
    DIENSTGEBER_KUENDIGUNG = "dienstgeberKuendigung"
    EINVERNEHMLICHE_LOESUNG = "einvernehmlicheLoesung"
    BEGRUENDETE_ENTLASSUNG = "begruendeteEntlassung"

    @property
    def display_name(self) -> str:
        return {
            Kuendigungsart.DIENSTNEHMER_KUENDIGUNG: "Dienstnehmerkündigung",
            Kuendigungsart.DIENSTGEBER_KUENDIGUNG: "Dienstgeberkündigung",
            Kuendigungsart.EINVERNEHMLICHE_LOESUNG: "Einvernehmliche Auflösung",
            Kuendigungsart.BEGRUENDETE_ENTLASSUNG: "Begründete Entlassung / unber. Austritt",
        }[self]

    @property
    def hinweis_text(self) -> str:
        return {
            Kuendigungsart.DIENSTNEHMER_KUENDIGUNG: (
                "Bei Dienstnehmerkündigung gebühren 13. und 14. Gehalt grundsätzlich aliquot bis zum "
                "Stichtag. Wurde bereits zu viel ausbezahlt, kann der Kollektivvertrag eine Rückverrechnung vorsehen."
            ),
            Kuendigungsart.DIENSTGEBER_KUENDIGUNG: (
                "Bei Dienstgeberkündigung gebühren Sonderzahlungen aliquot bis zum Stichtag. Manche "
                "Kollektivverträge schließen eine Rückverrechnung bereits bezogener Sonderzahlungen bei DG-Kündigung aus."
            ),
            Kuendigungsart.EINVERNEHMLICHE_LOESUNG: (
                "Bei einvernehmlicher Auflösung gebühren Sonderzahlungen und Urlaubsersatzleistung "
                "grundsätzlich aliquot bis zum vereinbarten Stichtag."
            ),
            Kuendigungsart.BEGRUENDETE_ENTLASSUNG: (
                "Bei verschuldeter Entlassung oder unberechtigtem vorzeitigem Austritt sehen viele "
                "Kollektivverträge (und § 16 AngG teilweise) den Verlust noch nicht fälliger Sonderzahlungsansprüche vor."
            ),
        }[self]


class AliquotierungBasis(str, Enum):
    """Proration basis for termination calculations."""

    KALENDERTAGE = "kalendertage"
    MONATE_ZWOELFTEL = "monateZwoelftel"

    @property
    def display_name(self) -> str:
        return {
            AliquotierungBasis.KALENDERTAGE: "Kalendertage (365/366) – Standard",
            AliquotierungBasis.MONATE_ZWOELFTEL: "Monatszwölftel (1/12)",
        }[self]


class Urlaubsmodell(str, Enum):
    """Weekly work schedule model for Urlaubsersatzleistung."""

    ARBEITSTAGE_25 = "arbeitstage25"
    WERKTAGE_30 = "werktage30"

    @property
    def display_name(self) -> str:
        return {
            Urlaubsmodell.ARBEITSTAGE_25: "5-Tage-Woche (25 AT, Teiler 22)",
            Urlaubsmodell.WERKTAGE_30: "6-Tage-Woche (30 WT, Teiler 26)",
        }[self]

    @property
    def annual_days(self) -> float:
        return 25.0 if self == Urlaubsmodell.ARBEITSTAGE_25 else 30.0

    @property
    def divisor(self) -> float:
        return 22.0 if self == Urlaubsmodell.ARBEITSTAGE_25 else 26.0

    @property
    def sv_extension_multiplier(self) -> float:
        return (7.0 / 5.0) if self == Urlaubsmodell.ARBEITSTAGE_25 else (7.0 / 6.0)


class UrlaubsjahrModus(str, Enum):
    """Vacation year start basis."""

    EINTRITTSDATUM = "eintrittsdatum"
    KALENDERJAHR = "kalenderjahr"

    @property
    def display_name(self) -> str:
        return {
            UrlaubsjahrModus.EINTRITTSDATUM: "Ab Eintrittsdatum (gesetzl. Standard)",
            UrlaubsjahrModus.KALENDERJAHR: "Kalenderjahr (1. Jänner)",
        }[self]


class GehaltSection(str, Enum):
    """UI sections for JSON export."""

    UEBERSICHT = "uebersicht"
    SONDERZAHLUNGEN = "sonderzahlungen"
    KUENDIGUNG = "kuendigung"
    GEHALTSZETTEL = "gehaltszettel"
    JAHRESVERLAUF = "jahresverlauf"

    @property
    def title(self) -> str:
        return {
            GehaltSection.UEBERSICHT: "Übersicht (Brutto-Netto)",
            GehaltSection.SONDERZAHLUNGEN: "13. & 14. Gehalt",
            GehaltSection.KUENDIGUNG: "Kündigung & Stichtag",
            GehaltSection.GEHALTSZETTEL: "Gehaltszettel (PDF)",
            GehaltSection.JAHRESVERLAUF: "Jahresverlauf & Tarif 2026",
        }[self]


class SalaryAdjustment(BaseModel):
    """A mid-year salary adjustment starting from a given calendar month (2 = Feb ... 12 = Dez)."""

    model_config = ConfigDict(populate_by_name=True)

    id: str = Field(default_factory=lambda: str(uuid4()).upper())
    effective_month: int = Field(alias="effectiveMonth")
    new_gross_monthly: float = Field(alias="newGrossMonthly")
    new_ueberstundenpauschale: float | None = Field(default=None, alias="newUeberstundenpauschale")
    bezeichnung: str = "Gehaltsanpassung"

    @field_validator("effective_month")
    @classmethod
    def _clamp_month(cls, v: int) -> int:
        return min(12, max(2, v))

    @field_validator("new_gross_monthly")
    @classmethod
    def _non_negative_gross(cls, v: float) -> float:
        return max(0.0, v)

    @field_validator("new_ueberstundenpauschale")
    @classmethod
    def _non_negative_uep(cls, v: float | None) -> float | None:
        return max(0.0, v) if v is not None else None


class SalaryInput(BaseModel):
    """User salary and tax deduction inputs."""

    model_config = ConfigDict(populate_by_name=True)

    gross_monthly: float = Field(default=3_500.0, alias="grossMonthly")
    bundesland: Bundesland = Bundesland.WIEN

    # Gehaltsmodell: Grundgehalt / Überstundenpauschale / All-In
    gehaltsmodell: Gehaltsmodell = Gehaltsmodell.NORMAL
    ueberstundenpauschale_monat: float = Field(default=0.0, alias="ueberstundenpauschaleMonat")
    all_in_grundgehalt_monat: float = Field(default=3_000.0, alias="allInGrundgehaltMonat")
    pauschalierte_ueberstunden: float = Field(default=0.0, alias="pauschalierteUeberstunden")
    ueberstunden_teiler: float = Field(default=167.0, alias="ueberstundenTeiler")
    auto_extract_paragraph68_abs2: bool = Field(default=True, alias="autoExtractParagraph68Abs2")
    uep_in_sonderzahlungen: bool = Field(default=False, alias="uepInSonderzahlungen")

    # Lohnzettel-Positionen (§ 68, § 26, § 3 / § 124, § 67 Abs. 3–8)
    zulagen_zuschlaege68_manuell_monat: float = Field(
        default=0.0, alias="zulagenZuschlaege68ManuellMonat"
    )
    steuerfrei26_monat: float = Field(default=0.0, alias="steuerfrei26Monat")
    steuerfrei3_und124_monat: float = Field(default=0.0, alias="steuerfrei3Und124Monat")
    steuerfrei3_und124_sv_pflichtig: bool = Field(
        default=False, alias="steuerfrei3Und124SVPflichtig"
    )
    bezuege67_abs3_bis8_jahr: float = Field(default=0.0, alias="bezuege67Abs3Bis8Jahr")

    # Sachbezug & Absetzbeträge
    sachbezug_monthly: float = Field(default=0.0, alias="sachbezugMonthly")
    pendlerpauschale: PendlerpauschaleTyp = PendlerpauschaleTyp.KEINE
    pendler_km: int = Field(default=0, alias="pendlerKm")
    kinder_unter18: int = Field(default=0, alias="kinderUnter18")
    kinder_ab18: int = Field(default=0, alias="kinderAb18")
    familienbonus_halb: bool = Field(default=False, alias="familienbonusHalb")
    alleinverdiener_oder_erzieher: bool = Field(
        default=False, alias="alleinverdienerOderErzieher"
    )

    # Sonderzahlungen & unterjährige Gehaltsanpassungen
    custom_uz_brutto: float | None = Field(default=None, alias="customUZBrutto")
    custom_wr_brutto: float | None = Field(default=None, alias="customWRBrutto")
    extra_bonus_brutto: float = Field(default=0.0, alias="extraBonusBrutto")
    uz_payout_month: int = Field(default=6, alias="uzPayoutMonth")
    wr_payout_month: int = Field(default=11, alias="wrPayoutMonth")
    gehaltsanpassungen: list[SalaryAdjustment] = Field(default_factory=list)
    sz_bemessungs_modus: SZBemessungsModus = Field(
        default=SZBemessungsModus.FAELLIGKEITSPRINZIP, alias="szBemessungsModus"
    )

    def input_for_month(self, month: int) -> SalaryInput:
        """Returns a resolved SalaryInput snapshot for a specific calendar month (1..12)."""
        copy = self.model_copy(deep=True)
        copy.gehaltsanpassungen = []

        indexed = list(enumerate(self.gehaltsanpassungen))
        indexed.sort(key=lambda pair: (pair[1].effective_month, pair[0]))

        for _, adj in indexed:
            if adj.effective_month <= month:
                copy.gross_monthly = max(0.0, adj.new_gross_monthly)
                if adj.new_ueberstundenpauschale is not None:
                    copy.ueberstundenpauschale_monat = max(0.0, adj.new_ueberstundenpauschale)
        return copy

    @property
    def grundgehalt_brutto_monat(self) -> float:
        g = max(0.0, self.gross_monthly)
        if self.gehaltsmodell in (Gehaltsmodell.NORMAL, Gehaltsmodell.UEBERSTUNDENPAUSCHALE):
            return g
        return min(max(0.0, self.all_in_grundgehalt_monat), g)

    @property
    def uep_oder_all_in_anteil_monat(self) -> float:
        if self.gehaltsmodell == Gehaltsmodell.NORMAL:
            return 0.0
        if self.gehaltsmodell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE:
            return max(0.0, self.ueberstundenpauschale_monat)
        return max(0.0, max(0.0, self.gross_monthly) - self.grundgehalt_brutto_monat)

    @property
    def resultierender_laufend_brutto_monat(self) -> float:
        if self.gehaltsmodell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE:
            return max(0.0, self.gross_monthly) + max(0.0, self.ueberstundenpauschale_monat)
        return max(0.0, self.gross_monthly)

    @property
    def effective_uz_brutto(self) -> float:
        if self.custom_uz_brutto is not None:
            return max(0.0, self.custom_uz_brutto)
        if self.gehaltsmodell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE:
            return (
                self.resultierender_laufend_brutto_monat
                if self.uep_in_sonderzahlungen
                else self.grundgehalt_brutto_monat
            )
        return self.resultierender_laufend_brutto_monat

    @property
    def effective_wr_brutto(self) -> float:
        if self.custom_wr_brutto is not None:
            return max(0.0, self.custom_wr_brutto)
        if self.gehaltsmodell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE:
            return (
                self.resultierender_laufend_brutto_monat
                if self.uep_in_sonderzahlungen
                else self.grundgehalt_brutto_monat
            )
        return self.resultierender_laufend_brutto_monat


class LohnzettelBreakdown(BaseModel):
    """Complete statutory Lohnzettel (L16) breakdown lines + final net payout."""

    model_config = ConfigDict(populate_by_name=True)

    bezuege_ohne26_entgelt: float = Field(alias="bezuegeOhne26Entgelt")
    zulagen_zuschlaege68: float = Field(alias="zulagenZuschlaege68")
    steuerfrei26: float = Field(alias="steuerfrei26")
    steuerfrei3_und124: float = Field(alias="steuerfrei3Und124")
    sv_beitrag_laufend: float = Field(alias="svBeitragLaufend")
    lst_beitrag_laufend: float = Field(alias="lstBeitragLaufend")
    bezuege67_abs1_und2: float = Field(alias="bezuege67Abs1Und2")
    jahressechstel: float
    ueberhang67_abs1_und2: float = Field(alias="ueberhang67Abs1Und2")
    bezuege67_abs3_bis8: float = Field(alias="bezuege67Abs3Bis8")
    sv_beitrag_sz: float = Field(alias="svBeitragSZ")
    lst_beitrag_sz: float = Field(alias="lstBeitragSZ")
    endbetrag_netto: float = Field(alias="endbetragNetto")

    @classmethod
    def zero(cls) -> LohnzettelBreakdown:
        return cls(
            bezuege_ohne26_entgelt=0.0,
            zulagen_zuschlaege68=0.0,
            steuerfrei26=0.0,
            steuerfrei3_und124=0.0,
            sv_beitrag_laufend=0.0,
            lst_beitrag_laufend=0.0,
            bezuege67_abs1_und2=0.0,
            jahressechstel=0.0,
            ueberhang67_abs1_und2=0.0,
            bezuege67_abs3_bis8=0.0,
            sv_beitrag_sz=0.0,
            lst_beitrag_sz=0.0,
            endbetrag_netto=0.0,
        )


class SVBreakdown(BaseModel):
    """Detailed social security breakdown for a single payroll element."""

    model_config = ConfigDict(populate_by_name=True)

    beitragsgrundlage: float
    is_geringfuegig: bool = Field(alias="isGeringfuegig")
    is_capped_at_hbg: bool = Field(alias="isCappedAtHBG")
    kv: float
    pv: float
    av: float
    av_rate: float = Field(alias="avRate")
    ak: float
    wf: float
    total: float

    @classmethod
    def zero(cls) -> SVBreakdown:
        return cls(
            beitragsgrundlage=0.0,
            is_geringfuegig=False,
            is_capped_at_hbg=False,
            kv=0.0,
            pv=0.0,
            av=0.0,
            av_rate=0.0,
            ak=0.0,
            wf=0.0,
            total=0.0,
        )


class MonthlyPayrollResult(BaseModel):
    """Monthly ongoing payroll result (laufender Bezug)."""

    model_config = ConfigDict(populate_by_name=True)

    grundgehalt_brutto: float = Field(alias="grundgehaltBrutto")
    uep_oder_all_in_anteil: float = Field(alias="uepOderAllInAnteil")
    resultierender_endbetrag_brutto: float = Field(alias="resultierenderEndbetragBrutto")
    zulagen68_auto_aus_uep: float = Field(alias="zulagen68AutoAusUEP")
    zulagen68_manuell: float = Field(alias="zulagen68Manuell")
    zulagen68_steuerfrei_gesamt: float = Field(alias="zulagen68SteuerfreiGesamt")
    steuerfrei26: float = Field(alias="steuerfrei26")
    steuerfrei3_und124: float = Field(alias="steuerfrei3Und124")
    bezuege_ohne26_entgelt: float = Field(alias="bezuegeOhne26Entgelt")
    gross_cash: float = Field(alias="grossCash")
    sachbezug: float
    sv: SVBreakdown
    pendlerpauschale_monat: float = Field(alias="pendlerpauschaleMonat")
    tax_base_monthly: float = Field(alias="taxBaseMonthly")
    tax_base_annual: float = Field(alias="taxBaseAnnual")
    marginal_tax_rate: float = Field(alias="marginalTaxRate")
    annual_tariff_tax: float = Field(alias="annualTariffTax")
    annual_credits_total: float = Field(alias="annualCreditsTotal")
    lohnsteuer: float
    netto: float
    lohnzettel: LohnzettelBreakdown


class SonderzahlungItemResult(BaseModel):
    """Result for an individual special payment (13th, 14th, or bonus)."""

    model_config = ConfigDict(populate_by_name=True)

    label: str
    gross: float
    within_jahressechstel: float = Field(alias="withinJahressechstel")
    sechstelueberhang: float
    sv: SVBreakdown
    lohnsteuer_beguenstigt: float = Field(alias="lohnsteuerBeguenstigt")
    lohnsteuer_ueberhang: float = Field(alias="lohnsteuerUeberhang")
    lohnsteuer_total: float = Field(alias="lohnsteuerTotal")
    netto: float


class SonderzahlungenSummary(BaseModel):
    """Combined summary for 13th, 14th, optional extra bonus, and § 67 (3-8) payments."""

    model_config = ConfigDict(populate_by_name=True)

    jahressechstel: float
    freigrenze_applied: bool = Field(alias="freigrenzeApplied")
    einschleifregelung_applied: bool = Field(alias="einschleifregelungApplied")
    urlaubszuschuss: SonderzahlungItemResult
    weihnachtsremuneration: SonderzahlungItemResult
    extra_bonus: SonderzahlungItemResult | None = Field(default=None, alias="extraBonus")
    bezuege67_abs3_bis8_brutto: float = Field(alias="bezuege67Abs3Bis8Brutto")
    bezuege67_abs3_bis8_lst: float = Field(alias="bezuege67Abs3Bis8LSt")
    bezuege67_abs3_bis8_netto: float = Field(alias="bezuege67Abs3Bis8Netto")
    total_gross: float = Field(alias="totalGross")
    total_sv: float = Field(alias="totalSV")
    total_lohnsteuer: float = Field(alias="totalLohnsteuer")
    total_netto: float = Field(alias="totalNetto")
    total_sechstelueberhang: float = Field(alias="totalSechstelueberhang")
    sz_hbg_used: float = Field(alias="szHBGUsed")
    sz_hbg_limit: float = Field(alias="szHBGLimit")


class AnnualPayrollResult(BaseModel):
    """Full annual payroll result (12 ongoing months + 13th + 14th + optional bonus / § 67 (3-8))."""

    model_config = ConfigDict(populate_by_name=True)

    params: TaxYearParameters
    monthly: MonthlyPayrollResult
    monthly_breakdown: list[MonthlyPayrollResult] = Field(alias="monthlyBreakdown")
    has_mid_year_adjustments: bool = Field(alias="hasMidYearAdjustments")
    sonderzahlungen: SonderzahlungenSummary
    annual_gross_cash: float = Field(alias="annualGrossCash")
    annual_sv: float = Field(alias="annualSV")
    annual_lohnsteuer: float = Field(alias="annualLohnsteuer")
    annual_lst_withheld_monthly: float = Field(alias="annualLStWithheldMonthly")
    annual_lst_actual_tariff: float = Field(alias="annualLStActualTariff")
    estimated_anv_refund: float = Field(alias="estimatedANVRefund")
    annual_netto: float = Field(alias="annualNetto")
    average_monthly_netto12: float = Field(alias="averageMonthlyNetto12")
    average_monthly_netto14: float = Field(alias="averageMonthlyNetto14")
    bvk_annual_employer: float = Field(alias="bvkAnnualEmployer")
    lohnzettel_jahr: LohnzettelBreakdown = Field(alias="lohnzettelJahr")


class TerminationInput(BaseModel):
    """Inputs for employment termination settlement (Kündigung zum Stichtag)."""

    model_config = ConfigDict(populate_by_name=True)

    eintrittsdatum: date = Field(default_factory=lambda: date(2025, 1, 1))
    stichtag: date = Field(default_factory=lambda: date(2026, 6, 30))
    kuendigungsart: Kuendigungsart = Kuendigungsart.DIENSTNEHMER_KUENDIGUNG
    aliquotierung_basis: AliquotierungBasis = Field(
        default=AliquotierungBasis.KALENDERTAGE, alias="aliquotierungBasis"
    )
    already_paid_uz_brutto: float = Field(default=0.0, alias="alreadyPaidUZBrutto")
    already_paid_wr_brutto: float = Field(default=0.0, alias="alreadyPaidWRBrutto")
    sz_verlust_bei_entlassung: bool = Field(default=True, alias="szVerlustBeiEntlassung")
    include_urlaubsersatzleistung: bool = Field(
        default=True, alias="includeUrlaubsersatzleistung"
    )
    urlaubsmodell: Urlaubsmodell = Urlaubsmodell.ARBEITSTAGE_25
    urlaubsjahr_modus: UrlaubsjahrModus = Field(
        default=UrlaubsjahrModus.EINTRITTSDATUM, alias="urlaubsjahrModus"
    )
    konsumierte_urlaubstage: float = Field(default=0.0, alias="konsumierteUrlaubstage")
    alturlaub_tage: float = Field(default=0.0, alias="alturlaubTage")

    @field_validator("eintrittsdatum", "stichtag", mode="before")
    @classmethod
    def _parse_dates(cls, v: date | datetime | str) -> date:
        return _parse_date_value(v)


class UrlaubsersatzleistungResult(BaseModel):
    """Result of unused vacation payout (Urlaubsersatzleistung § 10 UrlG)."""

    model_config = ConfigDict(populate_by_name=True)

    aliquote_tage_laufendes_jahr: float = Field(alias="aliquoteTageLaufendesJahr")
    offene_tage_laufendes_jahr: float = Field(alias="offeneTageLaufendesJahr")
    alturlaub_tage: float = Field(alias="alturlaubTage")
    gesamt_offene_tage: float = Field(alias="gesamtOffeneTage")
    laufend_brutto: float = Field(alias="laufendBrutto")
    sz_anteil_brutto: float = Field(alias="szAnteilBrutto")
    total_brutto: float = Field(alias="totalBrutto")
    sv_laufend: float = Field(alias="svLaufend")
    sv_sz: float = Field(alias="svSZ")
    sv_total: float = Field(alias="svTotal")
    lst_laufend: float = Field(alias="lstLaufend")
    lst_sz_beguenstigt: float = Field(alias="lstSZBeguenstigt")
    lst_sz_ueberhang: float = Field(alias="lstSZUeberhang")
    lohnsteuer_total: float = Field(alias="lohnsteuerTotal")
    netto_total: float = Field(alias="nettoTotal")
    sv_verlaengerung_kalendertage: int = Field(alias="svVerlaengerungKalendertage")
    sv_ende_datum: date = Field(alias="svEndeDatum")


class TerminationResult(BaseModel):
    """Full termination settlement calculation (Kündigung zum Stichtag)."""

    model_config = ConfigDict(populate_by_name=True)

    is_valid_date_range: bool = Field(alias="isValidDateRange")
    year: int
    days_in_year: int = Field(alias="daysInYear")
    days_employed_in_year: int = Field(alias="daysEmployedInYear")
    aliquot_factor: float = Field(alias="aliquotFactor")
    exit_month_worked_days: int = Field(alias="exitMonthWorkedDays")
    exit_month_total_days: int = Field(alias="exitMonthTotalDays")
    exit_month_gross: float = Field(alias="exitMonthGross")
    exit_month_sv_breakdown: SVBreakdown = Field(alias="exitMonthSVBreakdown")
    exit_month_sv: float = Field(alias="exitMonthSV")
    exit_month_marginal_tax_rate: float = Field(alias="exitMonthMarginalTaxRate")
    exit_month_lst: float = Field(alias="exitMonthLSt")
    exit_month_netto: float = Field(alias="exitMonthNetto")
    uz_anspruch_brutto: float = Field(alias="uzAnspruchBrutto")
    uz_claim_sv: float = Field(alias="uzClaimSV")
    uz_claim_lst: float = Field(alias="uzClaimLSt")
    uz_anspruch_netto: float = Field(alias="uzAnspruchNetto")
    uz_bereits_erhalten_brutto: float = Field(alias="uzBereitsErhaltenBrutto")
    uz_paid_netto: float = Field(alias="uzPaidNetto")
    uz_differenz_brutto: float = Field(alias="uzDifferenzBrutto")
    wr_anspruch_brutto: float = Field(alias="wrAnspruchBrutto")
    wr_claim_sv: float = Field(alias="wrClaimSV")
    wr_claim_lst: float = Field(alias="wrClaimLSt")
    wr_anspruch_netto: float = Field(alias="wrAnspruchNetto")
    wr_bereits_erhalten_brutto: float = Field(alias="wrBereitsErhaltenBrutto")
    wr_paid_netto: float = Field(alias="wrPaidNetto")
    wr_differenz_brutto: float = Field(alias="wrDifferenzBrutto")
    sz_differenz_gesamt_brutto: float = Field(alias="szDifferenzGesamtBrutto")
    sz_claim_netto_total: float = Field(alias="szClaimNettoTotal")
    sz_paid_netto_total: float = Field(alias="szPaidNettoTotal")
    sz_claim_sv_total: float = Field(alias="szClaimSVTotal")
    sz_paid_sv_total: float = Field(alias="szPaidSVTotal")
    sz_diff_kv: float = Field(alias="szDiffKV")
    sz_diff_pv: float = Field(alias="szDiffPV")
    sz_diff_av: float = Field(alias="szDiffAV")
    sz_differenz_sv: float = Field(alias="szDifferenzSV")
    sz_claim_lst_beguenstigt: float = Field(alias="szClaimLStBeguenstigt")
    sz_claim_lst_ueberhang: float = Field(alias="szClaimLStUeberhang")
    sz_paid_lst_total: float = Field(alias="szPaidLStTotal")
    sz_diff_lst_beguenstigt: float = Field(alias="szDiffLStBeguenstigt")
    sz_diff_lst_ueberhang: float = Field(alias="szDiffLStUeberhang")
    sz_differenz_lst: float = Field(alias="szDifferenzLSt")
    sz_differenz_netto: float = Field(alias="szDifferenzNetto")
    ytd_laufend_brutto: float = Field(alias="ytdLaufendBrutto")
    kontrollsechstel: float
    kontrollsechstel_ueberhang: float = Field(alias="kontrollsechstelUeberhang")
    uel: UrlaubsersatzleistungResult | None = None
    endabrechnung_brutto: float = Field(alias="endabrechnungBrutto")
    endabrechnung_sv: float = Field(alias="endabrechnungSV")
    endabrechnung_lst: float = Field(alias="endabrechnungLSt")
    endabrechnung_netto: float = Field(alias="endabrechnungNetto")
    lohnzettel_endabrechnung: LohnzettelBreakdown = Field(alias="lohnzettelEndabrechnung")
    hinweise: list[str]


class MonthlyPayslipResult(BaseModel):
    """Complete monthly Austrian payslip (Gehaltszettel) for a given calendar month."""

    model_config = ConfigDict(populate_by_name=True)

    year: int
    month: int
    is_after_termination: bool = Field(alias="isAfterTermination")
    is_termination_month: bool = Field(alias="isTerminationMonth")
    termination_date: date | None = Field(default=None, alias="terminationDate")
    worked_days_in_month: int = Field(alias="workedDaysInMonth")
    total_days_in_month: int = Field(alias="totalDaysInMonth")

    # Bezüge (Brutto)
    gehalt_brutto: float = Field(alias="gehaltBrutto")
    uest_pauschale_grundlohn: float = Field(alias="uestPauschaleGrundlohn")
    uest_pauschale_zuschlag_frei: float = Field(alias="uestPauschaleZuschlagFrei")
    uest_pauschale_zuschlag_pflichtig: float = Field(alias="uestPauschaleZuschlagPflichtig")
    all_in_ueberzahlung: float = Field(alias="allInUeberzahlung")
    zulagen68_manuell: float = Field(alias="zulagen68Manuell")
    steuerfrei26: float = Field(alias="steuerfrei26")
    steuerfrei3_und124: float = Field(alias="steuerfrei3Und124")
    urlaubszuschuss: float
    weihnachtsremuneration: float
    extra_bonus: float = Field(alias="extraBonus")
    urlaubsersatzleistung: float
    summe_brutto: float = Field(alias="summeBrutto")

    # Abzüge
    sv_beitrag_laufend: float = Field(alias="svBeitragLaufend")
    sv_beitrag_sz: float = Field(alias="svBeitragSZ")
    sv_beitrag_sz_vormonate: float = Field(alias="svBeitragSZVormonate")
    lst_beitrag_laufend: float = Field(alias="lstBeitragLaufend")
    lst_beitrag_sz: float = Field(alias="lstBeitragSZ")
    lst_beitrag_sz_vormonate: float = Field(alias="lstBeitragSZVormonate")
    summe_gesetzliche_abzuege: float = Field(alias="summeGesetzlicheAbzuege")

    # Netto
    summe_netto: float = Field(alias="summeNetto")

    # BV & Urlaub
    bv_beitrag_monat: float = Field(alias="bvBeitragMonat")
    bv_beitrag_vormonate: float = Field(alias="bvBeitragVormonate")
    aliquoter_resturlaub_tage: float = Field(alias="aliquoterResturlaubTage")

    # Jahressummen (kumuliert bis inkl. gewählter Monat bzw. Stichtag)
    jahressummen: LohnzettelBreakdown
