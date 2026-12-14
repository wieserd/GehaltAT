"""Statutory Austrian payroll, social security, and tax parameters."""

from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class AVTier(BaseModel):
    """Tiered unemployment insurance rate (§ 2a AMPFG) based on monthly contribution base."""

    model_config = ConfigDict(populate_by_name=True)

    upper_bound: float = Field(alias="upperBound")
    rate: float


class TaxBracket(BaseModel):
    """Progressive income tax bracket (§ 33 EStG)."""

    model_config = ConfigDict(populate_by_name=True)

    lower_bound: float = Field(alias="lowerBound")
    upper_bound: float | None = Field(default=None, alias="upperBound")
    rate: float
    deduction_constant: float = Field(alias="deductionConstant")


class TaxYearParameters(BaseModel):
    """Statutory Austrian payroll, social security, and tax parameters for a given calendar year."""

    model_config = ConfigDict(populate_by_name=True)

    year: int

    # Sozialversicherung (ASVG)
    geringfuegigkeitsgrenze: float
    hbg_laufend_monat: float = Field(alias="hbgLaufendMonat")
    hbg_laufend_tag: float = Field(alias="hbgLaufendTag")
    hbg_sonderzahlung_jahr: float = Field(alias="hbgSonderzahlungJahr")
    kv_rate: float = Field(alias="kvRate")
    pv_rate: float = Field(alias="pvRate")
    ak_rate: float = Field(alias="akRate")
    wf_rate_standard: float = Field(alias="wfRateStandard")
    wf_rate_wien: float = Field(alias="wfRateWien")
    av_rate_full: float = Field(alias="avRateFull")
    av_tiers: list[AVTier] = Field(alias="avTiers")
    bvk_rate: float = Field(alias="bvkRate")

    # Einkommensteuer / Lohnsteuer (EStG § 33)
    werbungskostenpauschale_jahr: float = Field(alias="werbungskostenpauschaleJahr")
    verkehrsabsetzbetrag_jahr: float = Field(alias="verkehrsabsetzbetragJahr")
    pendlereuro_per_km_jahr: float = Field(alias="pendlereuroPerKmJahr")
    tax_brackets: list[TaxBracket] = Field(alias="taxBrackets")

    # Sonderzahlungen (§ 67 EStG / § 77 Abs. 4 EStG)
    sz_freibetrag: float = Field(alias="szFreibetrag")
    sz_freigrenze: float = Field(alias="szFreigrenze")
    sz_einschleif_sockel: float = Field(alias="szEinschleifSockel")
    sz_einschleif_rate: float = Field(alias="szEinschleifRate")
    sz_einschleif_max_j6: float = Field(alias="szEinschleifMaxJ6")
    sz_tier1_limit: float = Field(alias="szTier1Limit")
    sz_tier2_limit: float = Field(alias="szTier2Limit")
    sz_tier3_limit: float = Field(alias="szTier3Limit")
    sz_rate_tier1: float = Field(alias="szRateTier1")
    sz_rate_tier2: float = Field(alias="szRateTier2")
    sz_rate_tier3: float = Field(alias="szRateTier3")
    paragraph67_abs3_bis8_default_tax_rate: float = Field(
        default=0.06, alias="paragraph67Abs3Bis8DefaultTaxRate"
    )

    # Zulagen & Zuschläge (§ 68 EStG)
    paragraph68_abs1_limit_monat: float = Field(default=400.00, alias="paragraph68Abs1LimitMonat")
    paragraph68_abs2_limit_monat: float = Field(default=170.00, alias="paragraph68Abs2LimitMonat")
    paragraph68_abs2_max_stunden: float = Field(default=15.0, alias="paragraph68Abs2MaxStunden")
    standard_ueberstunden_teiler: float = Field(default=167.0, alias="standardUeberstundenTeiler")

    # Familienbonus Plus & AVAB/AEAB
    familienbonus_under18_jahr: float = Field(alias="familienbonusUnder18Jahr")
    familienbonus_over18_jahr: float = Field(alias="familienbonusOver18Jahr")
    avab_1_kind: float = Field(alias="avab1Kind")
    avab_2_kinder: float = Field(alias="avab2Kinder")
    avab_3_kinder: float = Field(alias="avab3Kinder")
    avab_zusatz_kind: float = Field(alias="avabZusatzKind")


AUSTRIA_2026 = TaxYearParameters(
    year=2026,
    geringfuegigkeitsgrenze=551.10,
    hbg_laufend_monat=6_930.00,
    hbg_laufend_tag=231.00,
    hbg_sonderzahlung_jahr=13_860.00,
    kv_rate=0.0387,
    pv_rate=0.1025,
    ak_rate=0.0050,
    wf_rate_standard=0.0050,
    wf_rate_wien=0.0075,
    av_rate_full=0.0295,
    av_tiers=[
        AVTier(upper_bound=2_225.00, rate=0.00),
        AVTier(upper_bound=2_427.00, rate=0.01),
        AVTier(upper_bound=2_630.00, rate=0.02),
    ],
    bvk_rate=0.0153,
    werbungskostenpauschale_jahr=132.00,
    verkehrsabsetzbetrag_jahr=496.00,
    pendlereuro_per_km_jahr=6.00,
    tax_brackets=[
        TaxBracket(lower_bound=0.0, upper_bound=13_539.0, rate=0.00, deduction_constant=0.0),
        TaxBracket(lower_bound=13_539.0, upper_bound=21_992.0, rate=0.20, deduction_constant=2_707.80),
        TaxBracket(lower_bound=21_992.0, upper_bound=36_458.0, rate=0.30, deduction_constant=4_907.00),
        TaxBracket(lower_bound=36_458.0, upper_bound=70_365.0, rate=0.40, deduction_constant=8_552.80),
        TaxBracket(lower_bound=70_365.0, upper_bound=104_859.0, rate=0.48, deduction_constant=14_182.00),
        TaxBracket(lower_bound=104_859.0, upper_bound=1_000_000.0, rate=0.50, deduction_constant=16_279.18),
        TaxBracket(lower_bound=1_000_000.0, upper_bound=None, rate=0.55, deduction_constant=66_279.18),
    ],
    sz_freibetrag=620.00,
    sz_freigrenze=2_615.00,
    sz_einschleif_sockel=2_490.00,
    sz_einschleif_rate=0.30,
    sz_einschleif_max_j6=25_000.00,
    sz_tier1_limit=25_000.00,
    sz_tier2_limit=50_000.00,
    sz_tier3_limit=83_333.00,
    sz_rate_tier1=0.06,
    sz_rate_tier2=0.27,
    sz_rate_tier3=0.3575,
    paragraph67_abs3_bis8_default_tax_rate=0.06,
    paragraph68_abs1_limit_monat=400.00,
    paragraph68_abs2_limit_monat=170.00,
    paragraph68_abs2_max_stunden=15.0,
    standard_ueberstunden_teiler=167.0,
    familienbonus_under18_jahr=2_000.16,
    familienbonus_over18_jahr=700.08,
    avab_1_kind=612.00,
    avab_2_kinder=828.00,
    avab_3_kinder=1_101.00,
    avab_zusatz_kind=273.00,
)
