"""FastAPI backend serving the offline Web-UI and payroll calculation / JSON / PDF endpoints."""

from __future__ import annotations

import argparse
import socket
import sys
import threading
import webbrowser
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any, Sequence

import uvicorn
from fastapi import FastAPI, HTTPException, Response
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, Field

from gehalt_at.calculator import AustrianPayrollCalculator
from gehalt_at.json_exporter import export_section_json
from gehalt_at.models import (
    AliquotierungBasis,
    Bundesland,
    Gehaltsmodell,
    GehaltSection,
    Kuendigungsart,
    PendlerpauschaleTyp,
    SalaryInput,
    SZBemessungsModus,
    TerminationInput,
    UrlaubsjahrModus,
    Urlaubsmodell,
)
from gehalt_at.pdf_exporter import default_payslip_filename, render_payslip_pdf

WEB_DIR = Path(__file__).resolve().parent / "web"
_CALCULATOR = AustrianPayrollCalculator()


class CalculateRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    salary_input: SalaryInput = Field(default_factory=SalaryInput, alias="salaryInput")
    termination_input: TerminationInput = Field(
        default_factory=TerminationInput, alias="terminationInput"
    )
    payslip_month: int = Field(default=6, ge=1, le=12, alias="payslipMonth")
    payslip_consider_termination: bool = Field(default=True, alias="payslipConsiderTermination")


def _enum_options() -> dict[str, list[dict[str, Any]]]:
    return {
        "bundeslaender": [{"id": x.value, "label": x.display_name} for x in Bundesland],
        "gehaltsmodelle": [{"id": x.value, "label": x.display_name} for x in Gehaltsmodell],
        "szBemessungsModi": [
            {"id": x.value, "label": x.display_name} for x in SZBemessungsModus
        ],
        "pendlerTypen": [
            {"id": x.value, "label": x.display_name, "monthlyAmount": x.monthly_amount}
            for x in PendlerpauschaleTyp
        ],
        "kuendigungsarten": [
            {"id": x.value, "label": x.display_name} for x in Kuendigungsart
        ],
        "aliquotierungsBasen": [
            {"id": x.value, "label": x.display_name} for x in AliquotierungBasis
        ],
        "urlaubsmodelle": [{"id": x.value, "label": x.display_name} for x in Urlaubsmodell],
        "urlaubsjahrModi": [
            {"id": x.value, "label": x.display_name} for x in UrlaubsjahrModus
        ],
    }


def create_app(on_ready_url: str | None = None) -> FastAPI:
    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        if on_ready_url is not None:
            print(f"GEHALT_AT_READY {on_ready_url}", flush=True)
        yield

    application = FastAPI(title="GehaltAT 2026", version="2.0.0", lifespan=lifespan)

    if WEB_DIR.is_dir():
        application.mount("/static", StaticFiles(directory=str(WEB_DIR)), name="static")

    @application.get("/")
    async def index() -> FileResponse:
        index_path = WEB_DIR / "index.html"
        if not index_path.is_file():
            raise HTTPException(status_code=404, detail="Web UI assets not found")
        return FileResponse(str(index_path))

    @application.get("/api/health")
    async def health() -> dict[str, str]:
        return {"status": "ok", "version": "2.0.0"}

    @application.get("/api/defaults")
    async def defaults() -> JSONResponse:
        req = CalculateRequest()
        return JSONResponse(
            content={
                "salaryInput": req.salary_input.model_dump(mode="json", by_alias=True),
                "terminationInput": req.termination_input.model_dump(mode="json", by_alias=True),
                "payslipMonth": req.payslip_month,
                "payslipConsiderTermination": req.payslip_consider_termination,
                "options": _enum_options(),
            }
        )

    @application.post("/api/calculate")
    async def calculate(req: CalculateRequest) -> JSONResponse:
        annual = _CALCULATOR.calculate_annual_payroll(req.salary_input)
        termination = _CALCULATOR.calculate_termination(req.salary_input, req.termination_input)
        payslip_year = req.termination_input.stichtag.year
        payslip = _CALCULATOR.calculate_monthly_payslip(
            salary_input=req.salary_input,
            termination_input=req.termination_input,
            year=payslip_year,
            month=req.payslip_month,
            consider_termination=req.payslip_consider_termination,
        )
        return JSONResponse(
            content={
                "annualResult": annual.model_dump(mode="json", by_alias=True),
                "terminationResult": termination.model_dump(mode="json", by_alias=True),
                "payslipYear": payslip_year,
                "payslipResult": payslip.model_dump(mode="json", by_alias=True),
            }
        )

    @application.post("/api/export-json/{section}")
    async def export_json(section: GehaltSection, req: CalculateRequest) -> JSONResponse:
        formatted_json = export_section_json(
            section=section,
            salary_input=req.salary_input,
            termination_input=req.termination_input,
            payslip_month=req.payslip_month,
            payslip_consider_termination=req.payslip_consider_termination,
            calculator=_CALCULATOR,
        )
        return JSONResponse(content={"section": section.value, "json": formatted_json})

    @application.post("/api/payslip/pdf")
    async def payslip_pdf(req: CalculateRequest) -> Response:
        payslip_year = req.termination_input.stichtag.year
        payslip = _CALCULATOR.calculate_monthly_payslip(
            salary_input=req.salary_input,
            termination_input=req.termination_input,
            year=payslip_year,
            month=req.payslip_month,
            consider_termination=req.payslip_consider_termination,
        )
        pdf_bytes = render_payslip_pdf(payslip=payslip, salary_input=req.salary_input)
        filename = default_payslip_filename(payslip)
        return Response(
            content=pdf_bytes,
            media_type="application/pdf",
            headers={
                "Content-Disposition": f'attachment; filename="{filename}"',
                "X-Payslip-Filename": filename,
            },
        )

    return application


app = create_app()


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="GehaltAT 2026 FastAPI Server")
    parser.add_argument("--host", default="127.0.0.1", help="Bind host (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=0, help="Bind port (0 = free ephemeral port)")
    parser.add_argument("--open", action="store_true", help="Open Web UI in default browser")
    args = parser.parse_args(list(sys.argv[1:] if argv is None else argv))

    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    sock.bind((args.host, args.port))
    sock.listen(128)
    actual_port = sock.getsockname()[1]
    url = f"http://{args.host}:{actual_port}"

    if args.open:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()

    server_app = create_app(on_ready_url=url)
    config = uvicorn.Config(
        server_app,
        host=args.host,
        port=actual_port,
        log_level="warning",
        access_log=False,
    )
    server = uvicorn.Server(config)
    try:
        import asyncio

        asyncio.run(server.serve(sockets=[sock]))
    except KeyboardInterrupt:
        pass
    finally:
        try:
            sock.close()
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
