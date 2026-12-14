"""Section JSON exporter (1:1 port of SectionJSONExporter.swift)."""

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Any

from pydantic import BaseModel, ConfigDict, Field

from gehalt_at.calculator import AustrianPayrollCalculator
from gehalt_at.models import (
    AnnualPayrollResult,
    GehaltSection,
    MonthlyPayslipResult,
    SalaryInput,
    SonderzahlungenSummary,
    TerminationInput,
    TerminationResult,
)


class _UebersichtPayload(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    section: str
    section_title: str = Field(alias="sectionTitle")
    exported_at: str = Field(alias="exportedAt")
    salary_input: SalaryInput = Field(alias="salaryInput")
    annual_result: AnnualPayrollResult = Field(alias="annualResult")


class _SonderzahlungenPayload(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    section: str
    section_title: str = Field(alias="sectionTitle")
    exported_at: str = Field(alias="exportedAt")
    salary_input: SalaryInput = Field(alias="salaryInput")
    sonderzahlungen: SonderzahlungenSummary
    annual_gross_cash: float = Field(alias="annualGrossCash")
    annual_netto: float = Field(alias="annualNetto")
    estimated_anv_refund: float = Field(alias="estimatedANVRefund")


class _KuendigungPayload(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    section: str
    section_title: str = Field(alias="sectionTitle")
    exported_at: str = Field(alias="exportedAt")
    salary_input: SalaryInput = Field(alias="salaryInput")
    termination_input: TerminationInput = Field(alias="terminationInput")
    termination_result: TerminationResult = Field(alias="terminationResult")


class _GehaltszettelPayload(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    section: str
    section_title: str = Field(alias="sectionTitle")
    exported_at: str = Field(alias="exportedAt")
    salary_input: SalaryInput = Field(alias="salaryInput")
    termination_input: TerminationInput = Field(alias="terminationInput")
    payslip_year: int = Field(alias="payslipYear")
    payslip_month: int = Field(alias="payslipMonth")
    payslip_consider_termination: bool = Field(alias="payslipConsiderTermination")
    payslip_result: MonthlyPayslipResult = Field(alias="payslipResult")


class _JahresverlaufPayload(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    section: str
    section_title: str = Field(alias="sectionTitle")
    exported_at: str = Field(alias="exportedAt")
    salary_input: SalaryInput = Field(alias="salaryInput")
    annual_result: AnnualPayrollResult = Field(alias="annualResult")


def export_section_dict(
    section: GehaltSection,
    salary_input: SalaryInput,
    termination_input: TerminationInput,
    payslip_month: int = 6,
    payslip_consider_termination: bool = True,
    calculator: AustrianPayrollCalculator | None = None,
) -> dict[str, Any]:
    """Builds the JSON-serializable dict for a section matching Swift's SectionJSONExporter."""
    calc = calculator or AustrianPayrollCalculator()
    exported_at = datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

    payload: BaseModel
    if section == GehaltSection.UEBERSICHT:
        annual = calc.calculate_annual_payroll(salary_input)
        payload = _UebersichtPayload(
            section=section.value,
            section_title=section.title,
            exported_at=exported_at,
            salary_input=salary_input,
            annual_result=annual,
        )
    elif section == GehaltSection.SONDERZAHLUNGEN:
        annual = calc.calculate_annual_payroll(salary_input)
        payload = _SonderzahlungenPayload(
            section=section.value,
            section_title=section.title,
            exported_at=exported_at,
            salary_input=salary_input,
            sonderzahlungen=annual.sonderzahlungen,
            annual_gross_cash=annual.annual_gross_cash,
            annual_netto=annual.annual_netto,
            estimated_anv_refund=annual.estimated_anv_refund,
        )
    elif section == GehaltSection.KUENDIGUNG:
        termination = calc.calculate_termination(salary_input, termination_input)
        payload = _KuendigungPayload(
            section=section.value,
            section_title=section.title,
            exported_at=exported_at,
            salary_input=salary_input,
            termination_input=termination_input,
            termination_result=termination,
        )
    elif section == GehaltSection.GEHALTSZETTEL:
        payslip_year = termination_input.stichtag.year
        payslip = calc.calculate_monthly_payslip(
            salary_input=salary_input,
            termination_input=termination_input,
            year=payslip_year,
            month=payslip_month,
            consider_termination=payslip_consider_termination,
        )
        payload = _GehaltszettelPayload(
            section=section.value,
            section_title=section.title,
            exported_at=exported_at,
            salary_input=salary_input,
            termination_input=termination_input,
            payslip_year=payslip_year,
            payslip_month=payslip_month,
            payslip_consider_termination=payslip_consider_termination,
            payslip_result=payslip,
        )
    else:  # JAHRESVERLAUF
        annual = calc.calculate_annual_payroll(salary_input)
        payload = _JahresverlaufPayload(
            section=section.value,
            section_title=section.title,
            exported_at=exported_at,
            salary_input=salary_input,
            annual_result=annual,
        )

    return payload.model_dump(mode="json", by_alias=True)


def export_section_json(
    section: GehaltSection,
    salary_input: SalaryInput,
    termination_input: TerminationInput,
    payslip_month: int = 6,
    payslip_consider_termination: bool = True,
    calculator: AustrianPayrollCalculator | None = None,
) -> str:
    """Serializes the active section's inputs and results into formatted ISO-8601 JSON."""
    data = export_section_dict(
        section=section,
        salary_input=salary_input,
        termination_input=termination_input,
        payslip_month=payslip_month,
        payslip_consider_termination=payslip_consider_termination,
        calculator=calculator,
    )
    return json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False)
