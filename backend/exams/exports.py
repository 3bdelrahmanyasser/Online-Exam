import csv
import io

from django.utils import timezone
from openpyxl import Workbook

HEADER = ["Name", "Email", "Status", "Score", "Total", "Percentage", "Submitted at"]
STATUS_TEXT = {"not_started": "Not started", "in_progress": "In progress", "submitted": "Submitted"}


def safe(value):
    """Stop Excel from running text that starts like a formula."""
    if isinstance(value, str) and value[:1] in ("=", "+", "-", "@"):
        return "'" + value
    return value


def num(value):
    if value is None:
        return ""
    return int(value) if float(value) == int(value) else value


def table(exam, rows, stats):
    data = [[safe(exam.title)], [safe(exam.subject)], [], HEADER]
    for r in rows:
        when = ""
        if r["submit_time"]:
            when = timezone.localtime(r["submit_time"]).strftime("%Y-%m-%d %H:%M")
        data.append([
            safe(r["name"]), safe(r["email"]), STATUS_TEXT[r["status"]],
            num(r["score"]), num(r["total"]), num(r["percentage"]), when,
        ])
    data += [
        [],
        ["Assigned students", stats["assigned"]],
        ["Submitted", stats["submitted"]],
        ["Average (%)", num(stats["average"])],
        ["Highest (%)", num(stats["highest"])],
        ["Lowest (%)", num(stats["lowest"])],
    ]
    return data


def build_csv(exam, rows, stats):
    buffer = io.StringIO()
    csv.writer(buffer).writerows(table(exam, rows, stats))
    return buffer.getvalue().encode("utf-8-sig")  # BOM, so Excel shows Arabic names correctly


def build_xlsx(exam, rows, stats):
    wb = Workbook()
    ws = wb.active
    ws.title = "Results"
    for line in table(exam, rows, stats):
        ws.append(line)
    for col, width in zip("ABCDEFG", (24, 30, 14, 8, 8, 12, 18)):
        ws.column_dimensions[col].width = width
    out = io.BytesIO()
    wb.save(out)
    return out.getvalue()