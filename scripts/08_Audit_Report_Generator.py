#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
模块 08：统一风险报告生成器（V2.0）

汇总各模块 CSV 输出，按统一风险规则分级（Critical / High / Medium / Low / Review），
生成：
    Risk_Findings.csv   —— 统一风险清单
    Audit_Summary.csv   —— 各模块发现数量按严重级别统计
    Audit_Report.html   —— HTML 审计报告（自包含样式，可直接浏览器打开）

仅使用 Python 标准库，无第三方依赖。

用法：
    python scripts/08_Audit_Report_Generator.py
    python scripts/08_Audit_Report_Generator.py --out-dir reports/summary --failed-logon-threshold 5
    python scripts/08_Audit_Report_Generator.py --windows-events data/sample_events.csv

输入解析规则：
    参数可以指向具体文件、目录或通配符；
    指向目录/通配符时自动选取最新匹配文件；
    找不到真实运行输出时，回退到 data/ 下的模拟数据（保证演示可复现）。
"""

import argparse
import csv
import glob
import html
import os
import sys
from datetime import datetime

SEVERITY_ORDER = {"Critical": 0, "High": 1, "Medium": 2, "Low": 3, "Review": 4}

SEVERITY_COLORS = {
    "Critical": "#b00020",
    "High": "#d32f2f",
    "Medium": "#f57c00",
    "Low": "#f9a825",
    "Review": "#1976d2",
}

# 各风险类型的统一处置建议
RECOMMENDATIONS = {
    "普通用户加入高权限组": "确认是否为临时授权；若无需保留，按权限回收流程移出高权限组并记录审批依据。",
    "高权限账号长期未登录": "核实账号用途与离岗情况；确认无需保留后禁用或删除，遵循最小权限原则。",
    "已禁用但仍有权限记录": "清理组成员关系，避免禁用账号残留权限被重新启用后滥用。",
    "服务账号缺少负责人信息": "补充负责人和用途说明，建立服务账号台账；优先核查具备高权限的服务账号。",
    "离职员工账号仍启用": "与部门负责人确认离职日期，按离职流程禁用/回收账号，并检查该账号近期登录记录。",
    "账号没有对应员工": "核实账号实际使用人；补录 EmployeeID 或确认后回收无主账号。",
    "账号与设备登记人员不一致": "核对设备实际使用人与交接记录，确认后更新资产台账或账号归属。",
    "资产分配给未知员工": "核对资产交接记录，更新资产台账或补录员工信息。",
    "一个员工拥有多个账号": "确认多账号是否为岗位职责所需（如管理员账号与日常账号分离）；清理不再使用的账号。",
    "已禁用账号出现登录成功事件": "立即核查该账号登录来源与操作记录，确认是否存在账号滥用或凭证泄露。",
    "同一账号短时间多次登录失败": "核查来源 IP 与时间段，确认是否为暴力破解尝试；必要时封禁来源并重置密码。",
    "Linux UID 0 非根账号": "仅 root 应持有 UID 0；核查该账号用途，改为 sudo 授权或禁用。",
    "Linux sudo 组成员": "确认该用户是否需要 sudo 权限；遵循最小权限原则，收敛到具体命令授权。",
    "高权限账号清单（信息项）": "供复核的高权限账号基线；定期核对成员变化。",
}


def find_input(path, prefixes, fallback=None):
    """解析输入：文件 / 目录 / 通配符 / 回退模拟数据。返回 (path, note) 或 (None, note)。"""
    if path and os.path.isfile(path):
        return path, ""
    if path:
        base = path if os.path.isdir(path) else os.path.dirname(path) or "."
        pattern = os.path.join(path, "*") if os.path.isdir(path) else path
    else:
        base = "."
        pattern = None

    candidates = []
    if pattern:
        for prefix in prefixes:
            if os.path.isdir(path):
                candidates.extend(glob.glob(os.path.join(path, prefix + "*.csv")))
            else:
                candidates.extend(glob.glob(pattern))
            if candidates:
                break
    if candidates:
        return max(candidates, key=os.path.getmtime), ""
    if fallback and os.path.isfile(fallback):
        return fallback, "（未找到真实运行输出，使用模拟数据 %s）" % fallback
    return None, "（未找到输入，跳过该来源）"


def read_csv(path):
    """读取 CSV（兼容 PowerShell Export-Csv 的 UTF-8 BOM）。"""
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def make_finding(module, finding_type, severity, target, details, source):
    if severity not in SEVERITY_ORDER:
        severity = "Review"  # 未知级别统一归入 Review
    return {
        "Module": module,
        "FindingType": finding_type,
        "Severity": severity,
        "TargetObject": target,
        "Details": details,
        "Recommendation": RECOMMENDATIONS.get(finding_type, "人工复核。"),
        "SourceFile": os.path.basename(source),
    }


def parse_days(value):
    try:
        return int(float(value))
    except (TypeError, ValueError):
        return None


def main():
    parser = argparse.ArgumentParser(description="模块 08：统一风险报告生成器")
    parser.add_argument("--accounts", default="data/sample_accounts.csv",
                        help="账号盘点 CSV（默认 data/sample_accounts.csv）")
    parser.add_argument("--priv-risk", default="reports/accounts",
                        help="模块 05 输出目录或 Privileged_Risk_*.csv 文件")
    parser.add_argument("--recon", default="reports/accounts",
                        help="模块 06 输出目录或 Reconciliation_Findings_*.csv 文件")
    parser.add_argument("--linux-priv", default=None,
                        help="模块 07 输出目录或 Linux_Privileged_Accounts_*.csv（默认自动发现，回退模拟数据）")
    parser.add_argument("--windows-events", default=None,
                        help="模块 02 输出目录或 Windows_Security_Audit_*.csv（默认自动发现，回退模拟数据）")
    parser.add_argument("--out-dir", default="reports/summary", help="报告输出目录")
    parser.add_argument("--failed-logon-threshold", type=int, default=5,
                        help="同一账号登录失败次数阈值（默认 5）")
    args = parser.parse_args()

    out_dir = args.out_dir
    os.makedirs(out_dir, exist_ok=True)

    findings = []
    skipped = []

    # ---------- 模块 05：高权限账号风险 ----------
    priv_path, note = find_input(args.priv_risk, ["Privileged_Risk_"], "data/sample_privileged_risk.csv")
    if priv_path:
        for row in read_csv(priv_path):
            findings.append(make_finding(
                "模块05-高权限账号风险",
                row.get("RiskType", ""),
                row.get("SeveritySuggestion", "Review"),
                row.get("SamAccountName", ""),
                row.get("RiskDetail", ""),
                priv_path))
    else:
        skipped.append("模块05：" + note)

    # ---------- 模块 06：账号与资产核对 ----------
    recon_path, note = find_input(args.recon, ["Reconciliation_Findings_"], "data/sample_reconciliation.csv")
    if recon_path:
        for row in read_csv(recon_path):
            findings.append(make_finding(
                "模块06-账号资产核对",
                row.get("FindingType", ""),
                row.get("SeveritySuggestion", "Review"),
                row.get("SamAccountName", "") or row.get("AssetTag", ""),
                row.get("Details", ""),
                recon_path))
    else:
        skipped.append("模块06：" + note)

    # ---------- 模块 07：Linux 用户与 sudo 权限 ----------
    linux_path = args.linux_priv
    if linux_path is None:
        linux_path = "reports/linux_logs"
    linux_file, note = find_input(linux_path, ["Linux_Privileged_Accounts_"], "data/sample_linux_privileged.csv")
    if linux_file:
        for row in read_csv(linux_file):
            user = row.get("UserName", "")
            is_uid0 = row.get("IsUID0", "False").strip().lower() == "true"
            in_priv = row.get("InPrivilegedGroup", "False").strip().lower() == "true"
            in_sudoers = row.get("SudoersMatch", "False").strip().lower() == "true"

            if is_uid0 and user != "root":
                findings.append(make_finding(
                    "模块07-Linux权限", "Linux UID 0 非根账号", "Critical", user,
                    "账号 %s 的 UID 为 0（非 root）" % user, linux_file))
            elif (in_priv or in_sudoers) and user != "root":
                findings.append(make_finding(
                    "模块07-Linux权限", "Linux sudo 组成员", "Review", user,
                    "账号 %s 属于特权组/sudoers：%s" % (user, row.get("PrivilegeSource", "")), linux_file))
    else:
        skipped.append("模块07：" + note)

    # ---------- 模块 02 + 模块 08 统一规则：Windows 登录事件 ----------
    windows_path = args.windows_events
    if windows_path is None:
        windows_path = "reports/windows_logs"
    win_file, note = find_input(windows_path, ["Windows_Security_Audit_"], "data/sample_events.csv")
    accounts = []
    if os.path.isfile(args.accounts):
        accounts = read_csv(args.accounts)
    account_enabled = {row.get("SamAccountName", ""): row.get("Enabled", "") for row in accounts}

    if win_file:
        events = read_csv(win_file)

        # 规则 1：已禁用账号出现登录成功事件（4624）
        for row in events:
            try:
                event_id = str(row.get("EventID", "")).strip()
            except Exception:
                continue
            target = row.get("TargetUser", "")
            if not target or target.endswith("$"):
                continue
            if event_id == "4624" and account_enabled.get(target, "").lower() == "false":
                findings.append(make_finding(
                    "模块08-统一规则", "已禁用账号出现登录成功事件", "High", target,
                    "已禁用账号 %s 在 %s 出现 4624 登录成功事件（来源 %s）"
                    % (target, row.get("TimeCreated", ""), row.get("IpAddress", "-")), win_file))

        # 规则 2：同一账号短时间多次登录失败（4625）
        failed = {}
        for row in events:
            if str(row.get("EventID", "")).strip() != "4625":
                continue
            target = row.get("TargetUser", "")
            if not target:
                continue
            failed.setdefault(target, []).append(row.get("IpAddress", "-"))
        for target, ips in failed.items():
            if len(ips) >= args.failed_logon_threshold:
                findings.append(make_finding(
                    "模块08-统一规则", "同一账号短时间多次登录失败", "Medium", target,
                    "账号 %s 登录失败 %d 次（阈值 %d），来源 IP：%s"
                    % (target, len(ips), args.failed_logon_threshold, ", ".join(sorted(set(ips)))), win_file))
    else:
        skipped.append("模块02/08：" + note)

    # ---------- 模块 04：高权限账号清单（信息项） ----------
    mem_file, note = find_input("reports/accounts", ["Group_Membership_"], None)
    if mem_file:
        priv_users = {}
        for row in read_csv(mem_file):
            if row.get("PrivilegeLevel", "") in ("High", "Medium"):
                priv_users.setdefault(row.get("SamAccountName", ""), []).append(row.get("GroupName", ""))
        if priv_users:
            findings.append(make_finding(
                "模块04-安全组权限", "高权限账号清单（信息项）", "Review",
                ", ".join(sorted(priv_users)),
                "高权限账号共 %d 个：%s" % (len(priv_users), ", ".join(sorted(priv_users))), mem_file))

    # ---------- 排序与编号 ----------
    findings.sort(key=lambda f: (SEVERITY_ORDER.get(f["Severity"], 9), f["Module"], f["TargetObject"]))
    for i, finding in enumerate(findings, 1):
        finding["RiskID"] = "R-%03d" % i

    # ---------- Risk_Findings.csv ----------
    risk_csv = os.path.join(out_dir, "Risk_Findings.csv")
    if findings:
        with open(risk_csv, "w", encoding="utf-8-sig", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=list(findings[0].keys()))
            writer.writeheader()
            writer.writerows(findings)

    # ---------- Audit_Summary.csv ----------
    summary = {}
    for finding in findings:
        module = finding["Module"]
        summary.setdefault(module, {"Module": module, "FindingCount": 0,
                                    "Critical": 0, "High": 0, "Medium": 0, "Low": 0, "Review": 0})
        summary[module]["FindingCount"] += 1
        if finding["Severity"] in summary[module]:
            summary[module][finding["Severity"]] += 1
        else:
            summary[module]["Review"] += 1  # 未知级别归入 Review，避免汇总中断

    summary_csv = os.path.join(out_dir, "Audit_Summary.csv")
    with open(summary_csv, "w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=["Module", "FindingCount", "Critical", "High", "Medium", "Low", "Review"])
        writer.writeheader()
        for module in sorted(summary):
            writer.writerow(summary[module])

    # ---------- Audit_Report.html ----------
    now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    severity_counts = {level: sum(1 for f in findings if f["Severity"] == level)
                       for level in SEVERITY_ORDER}

    cards = "".join(
        '<div class="card" style="border-top:4px solid %s">'
        '<div class="card-num">%d</div><div class="card-label">%s</div></div>'
        % (SEVERITY_COLORS[level], severity_counts[level], level)
        for level in SEVERITY_ORDER)

    rows_html = ""
    for f in findings:
        color = SEVERITY_COLORS.get(f["Severity"], "#666")
        rows_html += (
            "<tr>"
            "<td>%s</td><td>%s</td>"
            '<td><span class="chip" style="background:%s">%s</span></td>'
            "<td>%s</td><td>%s</td><td>%s</td><td>%s</td>"
            "</tr>"
            % (html.escape(f["RiskID"]), html.escape(f["Module"]),
               color, html.escape(f["Severity"]),
               html.escape(f["FindingType"]), html.escape(f["TargetObject"]),
               html.escape(f["Details"]), html.escape(f["Recommendation"])))

    summary_rows = ""
    for module in sorted(summary):
        s = summary[module]
        summary_rows += (
            "<tr><td>%s</td><td>%d</td><td>%d</td><td>%d</td><td>%d</td><td>%d</td><td>%d</td></tr>"
            % (html.escape(module), s["FindingCount"], s["Critical"], s["High"], s["Medium"], s["Low"], s["Review"]))

    skipped_html = ""
    if skipped:
        items = "".join("<li>%s</li>" % html.escape(s) for s in skipped)
        skipped_html = '<div class="note"><strong>未参与汇总的来源：</strong><ul>%s</ul></div>' % items

    html_doc = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<title>IT-Audit-Toolkit V2.0 审计报告</title>
<style>
    body {{ font-family: "Microsoft YaHei", "Segoe UI", sans-serif; margin: 0; background: #f4f6f8; color: #222; }}
    .header {{ background: #1f2d3d; color: #fff; padding: 28px 40px; }}
    .header h1 {{ margin: 0 0 6px 0; font-size: 22px; }}
    .header .meta {{ color: #b0bec5; font-size: 13px; }}
    .container {{ padding: 24px 40px; max-width: 1280px; margin: 0 auto; }}
    .cards {{ display: flex; gap: 16px; margin: 18px 0 26px 0; flex-wrap: wrap; }}
    .card {{ background: #fff; border-radius: 8px; padding: 16px 26px; min-width: 130px; box-shadow: 0 1px 3px rgba(0,0,0,.12); }}
    .card-num {{ font-size: 30px; font-weight: 700; }}
    .card-label {{ color: #666; font-size: 13px; margin-top: 2px; }}
    h2 {{ font-size: 17px; border-left: 4px solid #1f2d3d; padding-left: 10px; margin: 30px 0 12px 0; }}
    table {{ border-collapse: collapse; width: 100%; background: #fff; font-size: 13px; box-shadow: 0 1px 3px rgba(0,0,0,.08); }}
    th, td {{ border: 1px solid #e0e4e8; padding: 8px 10px; text-align: left; vertical-align: top; }}
    th {{ background: #f0f3f6; white-space: nowrap; }}
    tr:nth-child(even) td {{ background: #fafbfc; }}
    .chip {{ color: #fff; padding: 2px 10px; border-radius: 10px; font-size: 12px; white-space: nowrap; }}
    .note {{ background: #fff8e1; border: 1px solid #ffe082; padding: 12px 16px; border-radius: 6px; font-size: 13px; margin-top: 18px; }}
    .footer {{ color: #888; font-size: 12px; padding: 24px 40px; line-height: 1.8; }}
</style>
</head>
<body>
<div class="header">
    <h1>IT Account &amp; Security Log Audit Toolkit — V2.0 统一审计报告</h1>
    <div class="meta">生成时间：{now}　|　风险发现：{total} 条　|　数据来源：模块 02 / 04 / 05 / 06 / 07 输出</div>
</div>
<div class="container">
    <div class="cards">{cards}</div>

    <h2>按模块统计</h2>
    <table>
        <tr><th>模块</th><th>发现数</th><th>Critical</th><th>High</th><th>Medium</th><th>Low</th><th>Review</th></tr>
        {summary_rows}
    </table>

    <h2>风险明细（按严重级别排序）</h2>
    <table>
        <tr><th>编号</th><th>模块</th><th>级别</th><th>风险类型</th><th>对象</th><th>详情</th><th>处置建议</th></tr>
        {rows_html}
    </table>

    {skipped_html}
</div>
<div class="footer">
    <strong>项目边界声明：</strong>本报告由个人学习项目 IT-Audit-Toolkit 自动生成，基于模拟数据或个人测试环境输出，
    不构成正式企业安全审计结论；所有风险条目均需人工复核后再执行任何账号或权限变更。<br>
    风险级别说明：Critical = 需立即处理（如 UID 0 非根账号、禁用账号仍有登录）｜ High = 高风险（离职未回收、普通用户持高权限、特权账号长期未登录）｜
    Medium = 中风险（权限残留、资产不一致、服务账号缺负责人）｜ Low = 低风险（多账号）｜ Review = 信息项（sudo 成员、特权账号基线）。
</div>
</body>
</html>
""".format(now=now, total=len(findings), cards=cards, summary_rows=summary_rows,
           rows_html=rows_html, skipped_html=skipped_html)

    html_path = os.path.join(out_dir, "Audit_Report.html")
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(html_doc)

    # ---------- 控制台摘要 ----------
    print()
    print("===== Unified Audit Report Summary =====")
    print("Total findings: %d" % len(findings))
    for level in SEVERITY_ORDER:
        print("  %-8s: %d" % (level, severity_counts[level]))
    if skipped:
        print()
        print("Skipped sources:")
        for s in skipped:
            print("  - %s" % s)
    print()
    print("Risk findings: %s" % risk_csv)
    print("Audit summary: %s" % summary_csv)
    print("HTML report:   %s" % html_path)


if __name__ == "__main__":
    main()
