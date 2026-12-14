"""DIN-A4 PDF generator for monthly Austrian payslips using ReportLab (1:1 layout of PayslipPDFExporter.swift)."""

from __future__ import annotations

from io import BytesIO

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas

from gehalt_at.formatting import (
    format_days,
    format_eur,
    format_short_date,
    format_signed_if_negative,
    month_name,
)
from gehalt_at.models import Gehaltsmodell, MonthlyPayslipResult, SalaryInput


def default_payslip_filename(payslip: MonthlyPayslipResult) -> str:
    """Returns the default PDF filename (e.g. 'Gehaltszettel_2026_06.pdf')."""
    return f"Gehaltszettel_{payslip.year}_{payslip.month:02d}.pdf"


def render_payslip_pdf(payslip: MonthlyPayslipResult, salary_input: SalaryInput) -> bytes:
    """Renders a clean black-on-white DIN-A4 PDF of the monthly Austrian payslip."""
    buffer = BytesIO()
    page_w, page_h = A4  # 595.27 x 841.89 pt
    margin = 28.0
    content_w = page_w - 2.0 * margin

    c = canvas.Canvas(buffer, pagesize=A4)
    c.setTitle(f"Gehaltszettel {month_name(payslip.month)} {payslip.year}")
    c.setAuthor("GehaltAT 2026")
    c.setSubject("Österreichische Monatsabrechnung")

    month_title = f"{month_name(payslip.month)} {payslip.year}"
    y = page_h - margin

    # Header
    c.setFillColor(colors.black)
    c.setFont("Helvetica-Bold", 15.5)
    c.drawString(margin, y - 14, "GEHALTSZETTEL / MONATSABRECHNUNG")

    c.setFillColor(colors.Color(0.3, 0.3, 0.3))
    c.setFont("Helvetica", 9.0)
    subtitle = (
        f"Abrechnungszeitraum: {month_title} · Bundesland: {salary_input.bundesland.display_name} "
        f"· {salary_input.gehaltsmodell.display_name}"
    )
    c.drawString(margin, y - 29, subtitle)

    if payslip.is_termination_month and payslip.termination_date is not None:
        box_w = 152.0
        box_h = 30.0
        box_x = page_w - margin - box_w
        box_y = y - 32.0
        c.setStrokeColor(colors.Color(0.85, 0.15, 0.15, alpha=0.7))
        c.setLineWidth(1.0)
        c.roundRect(box_x, box_y, box_w, box_h, 4.0, stroke=1, fill=0)

        c.setFillColor(colors.Color(0.82, 0.10, 0.10))
        c.setFont("Helvetica-Bold", 9.0)
        c.drawRightString(box_x + box_w - 7, box_y + 18, "ENDABRECHNUNG")

        c.setFillColor(colors.Color(0.3, 0.3, 0.3))
        c.setFont("Helvetica", 8.0)
        exit_str = format_short_date(payslip.termination_date)
        c.drawRightString(
            box_x + box_w - 7,
            box_y + 6,
            f"Austritt: {exit_str} ({payslip.worked_days_in_month}/{payslip.total_days_in_month} Tage)",
        )

    y -= 42.0
    c.setStrokeColor(colors.black)
    c.setLineWidth(0.9)
    c.line(margin, y, page_w - margin, y)
    y -= 14.0

    def draw_section(title: str, rows: list[tuple[str, str, bool, bool]]) -> None:
        """Draws a titled bordered section. Row tuple: (label, value, is_bold, divider_before)."""
        nonlocal y
        c.setFillColor(colors.black)
        c.setFont("Helvetica-Bold", 10.0)
        c.drawString(margin, y - 10, title)
        y -= 15.0

        row_h = 13.5
        pad_top = 6.0
        pad_bottom = 6.0
        divider_extra = sum(5.0 for _, _, _, div_before in rows if div_before)
        box_h = pad_top + pad_bottom + len(rows) * row_h + divider_extra

        box_bottom = y - box_h
        c.setStrokeColor(colors.Color(0.75, 0.75, 0.75))
        c.setLineWidth(0.75)
        c.roundRect(margin, box_bottom, content_w, box_h, 4.0, stroke=1, fill=0)

        cur_y = y - pad_top - 9.5
        for label, value, is_bold, div_before in rows:
            if div_before:
                c.setStrokeColor(colors.Color(0.82, 0.82, 0.82))
                c.setLineWidth(0.5)
                c.line(margin + 8, cur_y + 11.0, page_w - margin - 8, cur_y + 11.0)
                cur_y -= 5.0

            c.setFillColor(colors.black)
            c.setFont("Helvetica-Bold" if is_bold else "Helvetica", 9.0)
            c.drawString(margin + 8, cur_y, label)

            c.setFont("Helvetica-Bold" if is_bold else "Helvetica", 9.0)
            c.drawRightString(page_w - margin - 8, cur_y, value)
            cur_y -= row_h

        y = box_bottom - 11.0

    if payslip.is_after_termination:
        exit_txt = (
            format_short_date(payslip.termination_date)
            if payslip.termination_date is not None
            else ""
        )
        draw_section(
            f"Hinweis ({month_title})",
            [
                (
                    f"Monat liegt nach Austrittsdatum ({exit_txt}). Keine laufende Abrechnung.",
                    "",
                    False,
                    False,
                )
            ],
        )
    else:
        # 1. Bezüge (Brutto)
        bezuege_rows: list[tuple[str, str, bool, bool]] = [
            ("Gehalt (brutto)", format_eur(payslip.gehalt_brutto), False, False),
        ]
        if (
            payslip.uest_pauschale_grundlohn > 0
            or payslip.uest_pauschale_zuschlag_pflichtig > 0
            or salary_input.gehaltsmodell == Gehaltsmodell.UEBERSTUNDENPAUSCHALE
        ):
            bezuege_rows.append(
                ("ÜStd.Pauschale Grdl.", format_eur(payslip.uest_pauschale_grundlohn), False, False)
            )
            bezuege_rows.append(
                (
                    "ÜStd.Pauschale ZS pfl.",
                    format_eur(payslip.uest_pauschale_zuschlag_pflichtig),
                    False,
                    False,
                )
            )
            if payslip.uest_pauschale_zuschlag_frei > 0:
                bezuege_rows.append(
                    (
                        "ÜStd.Pauschale ZS frei (§ 68 Abs. 2)",
                        format_eur(payslip.uest_pauschale_zuschlag_frei),
                        False,
                        False,
                    )
                )
        if payslip.all_in_ueberzahlung > 0:
            bezuege_rows.append(
                ("All-In Überzahlung", format_eur(payslip.all_in_ueberzahlung), False, False)
            )
        if payslip.zulagen68_manuell != 0:
            bezuege_rows.append(
                ("Zulagen, Zuschläge § 68 EStG", format_eur(payslip.zulagen68_manuell), False, False)
            )
        if payslip.steuerfrei26 != 0:
            bezuege_rows.append(
                ("Steuerfrei § 26 EStG", format_eur(payslip.steuerfrei26), False, False)
            )
        if payslip.steuerfrei3_und124 != 0:
            bezuege_rows.append(
                (
                    "Steuerfrei § 3 und § 124 EStG",
                    format_eur(payslip.steuerfrei3_und124),
                    False,
                    False,
                )
            )
        bezuege_rows.append(
            ("Urlaubszuschuss", format_signed_if_negative(payslip.urlaubszuschuss), False, False)
        )
        if payslip.weihnachtsremuneration != 0:
            bezuege_rows.append(
                (
                    "Weihnachtsremuneration",
                    format_signed_if_negative(payslip.weihnachtsremuneration),
                    False,
                    False,
                )
            )
        if payslip.extra_bonus != 0:
            bezuege_rows.append(("Prämie / Bonus", format_eur(payslip.extra_bonus), False, False))
        if payslip.urlaubsersatzleistung != 0:
            bezuege_rows.append(
                ("Urlaubsersatzleistung", format_eur(payslip.urlaubsersatzleistung), False, False)
            )
        bezuege_rows.append(("Summe brutto", format_eur(payslip.summe_brutto), True, True))
        draw_section("Bezüge (Brutto)", bezuege_rows)

        # 2. Abzüge
        abzuege_rows: list[tuple[str, str, bool, bool]] = [
            ("SV-Beitrag lfd.", format_eur(payslip.sv_beitrag_laufend), False, False),
            ("SV Beitrag SZ", format_eur(payslip.sv_beitrag_sz), False, False),
            (
                "SV Beitrag SZ Vormonate",
                format_signed_if_negative(payslip.sv_beitrag_sz_vormonate),
                False,
                False,
            ),
            ("LSt-Beitrag lfd.", format_eur(payslip.lst_beitrag_laufend), False, False),
        ]
        if payslip.lst_beitrag_sz != 0:
            abzuege_rows.append(("LSt Beitrag SZ", format_eur(payslip.lst_beitrag_sz), False, False))
        abzuege_rows.append(
            (
                "LSt Beitrag SZ Vormonate",
                format_signed_if_negative(payslip.lst_beitrag_sz_vormonate),
                False,
                False,
            )
        )
        abzuege_rows.append(
            ("Summe gesetzliche Abzüge", format_eur(payslip.summe_gesetzliche_abzuege), True, True)
        )
        draw_section("Abzüge", abzuege_rows)

        # 3. Summe netto highlight box
        net_box_h = 26.0
        net_box_y = y - net_box_h
        c.setFillColor(colors.Color(0.93, 0.93, 0.93))
        c.setStrokeColor(colors.black)
        c.setLineWidth(1.0)
        c.roundRect(margin, net_box_y, content_w, net_box_h, 4.0, stroke=1, fill=1)

        c.setFillColor(colors.black)
        c.setFont("Helvetica-Bold", 11.5)
        c.drawString(margin + 10, net_box_y + 8.5, "Summe netto")
        c.setFont("Helvetica-Bold", 12.0)
        c.drawRightString(page_w - margin - 10, net_box_y + 8.5, format_eur(payslip.summe_netto))
        y = net_box_y - 12.0

        # 4. BV & Aliquoter Resturlaub
        draw_section(
            "Betriebliche Vorsorge (BVK 1,53 %) & Urlaub",
            [
                ("BV Beitrag", format_eur(payslip.bv_beitrag_monat), False, False),
                ("BV Beitrag Vormonate", format_eur(payslip.bv_beitrag_vormonate), False, False),
                (
                    "Aliquoter Resturlaub",
                    f"{format_days(payslip.aliquoter_resturlaub_tage)} Tage",
                    False,
                    False,
                ),
            ],
        )

    # 5. Jahressummen
    j = payslip.jahressummen
    draw_section(
        f"Jahressummen (kumuliert bis {month_title})",
        [
            ("Bezüge ohne § 26 EStG / Entgelt", format_eur(j.bezuege_ohne26_entgelt), False, False),
            ("Zulagen, Zuschläge § 68 EStG", format_eur(j.zulagen_zuschlaege68), False, False),
            ("Steuerfrei § 26 EStG", format_eur(j.steuerfrei26), False, False),
            ("Steuerfrei § 3 und § 124 EStG", format_eur(j.steuerfrei3_und124), False, False),
            ("SV-Beitrag lfd.", format_eur(j.sv_beitrag_laufend), False, False),
            ("LSt-Beitrag lfd.", format_eur(j.lst_beitrag_laufend), False, False),
            ("Bezüge § 67 (1, 2) EStG", format_eur(j.bezuege67_abs1_und2), False, False),
            ("Jahressechstel", format_eur(j.jahressechstel), False, False),
            ("Überhang § 67 (1, 2) EStG", format_eur(j.ueberhang67_abs1_und2), False, False),
            ("Bezüge § 67 (3-8) EStG", format_eur(j.bezuege67_abs3_bis8), False, False),
            ("SV Beitrag SZ", format_eur(j.sv_beitrag_sz), False, False),
            ("LSt Beitrag SZ", format_eur(j.lst_beitrag_sz), False, False),
        ],
    )

    # Footer
    c.setFillColor(colors.Color(0.45, 0.45, 0.45))
    c.setFont("Helvetica", 7.3)
    c.drawString(
        margin,
        max(margin - 6, y - 4),
        "Stand: Österreichisches Steuer- & Sozialversicherungsrecht 2026. Alle Angaben sind Richtwerte ohne Gewähr – maßgeblich ist der jeweilige Kollektivvertrag.",
    )

    c.showPage()
    c.save()
    return buffer.getvalue()
