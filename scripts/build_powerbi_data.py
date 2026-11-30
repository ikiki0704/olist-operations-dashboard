"""从已验证的两张分析 CSV 构建订单级 Power BI CSV。"""

import argparse
import csv
from decimal import Decimal
import os
from pathlib import Path
import re
import tempfile

from run_analysis import (ROOT, csv_digest, isolated_mysql, publish_csv,
                          read_result, run_mysql, sql_value, stage_results)


SCHEMA = "olist_portfolio_bi"
MODEL_NAMES = ("order_analysis", "item_analysis")
ITEM_FIELDS = {"order_id", "order_item_id", "price", "is_cross_state_item"}
ALLOWED_TYPES = re.compile(r"(?:INT|BIGINT|DATE|DATETIME|(?:CHAR|VARCHAR)\(\d+\)|DECIMAL\(\d+,\d+\))")


def load_models(target):
    target.write("CREATE DATABASE IF NOT EXISTS `{0}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin;\n"
                 "USE `{0}`;\n".format(SCHEMA))
    target.write("SET SESSION sql_mode = 'STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ONLY_FULL_GROUP_BY';\n")
    with (ROOT / "outputs/tables/04_model_fields.csv").open(encoding="utf-8-sig", newline="") as source:
        model_fields = list(csv.DictReader(source))
    inputs = {}
    for table in MODEL_NAMES:
        fields = [(r["COLUMN_NAME"], r["COLUMN_TYPE"].upper())
                  for r in model_fields if r["TABLE_NAME"] == table]
        if not fields or any(not re.fullmatch(r"[a-z][a-z0-9_]+", name)
                             or not ALLOWED_TYPES.fullmatch(field_type) for name, field_type in fields):
            raise ValueError("模型字段定义不合法：" + table)
        selected = [(i, name, field_type) for i, (name, field_type) in enumerate(fields)
                    if table == "order_analysis" or name in ITEM_FIELDS]
        definitions = ["`{}` {}".format(name, field_type) for _, name, field_type in selected]
        key = "order_id" if table == "order_analysis" else "order_id, order_item_id"
        target.write("DROP TABLE IF EXISTS {0};\nCREATE TABLE {0} ({1}, PRIMARY KEY ({2}));\n"
                     "START TRANSACTION;\n".format(table, ", ".join(definitions), key))
        path = ROOT / "data/cleaned" / (table + ".csv")
        digest = csv_digest(path)
        with path.open(encoding="utf-8-sig", newline="") as source:
            reader = csv.reader(source, strict=True)
            if next(reader) != [name for name, _ in fields]:
                raise ValueError("模型 CSV 字段与清单不符：" + path.name)
            batch = []
            count = 0
            for count, row in enumerate(reader, 1):
                if len(row) != len(fields):
                    raise ValueError("{} 第 {} 行列数错误".format(path.name, count))
                batch.append("(" + ",".join(sql_value(row[i], field_type) for i, _, field_type in selected) + ")")
                if len(batch) == 500:
                    target.write("INSERT INTO {} VALUES {};\n".format(table, ",".join(batch)))
                    batch.clear()
            if batch:
                target.write("INSERT INTO {} VALUES {};\n".format(table, ",".join(batch)))
        if not count or csv_digest(path) != digest:
            raise ValueError("模型 CSV 为空或在读取时发生改动：" + path.name)
        inputs[path] = digest
        target.write("COMMIT;\n")
    return inputs


def records(path, key):
    with path.open(encoding="utf-8-sig", newline="") as source:
        return {row[key]: row for row in csv.DictReader(source)}


def verify_baselines(directory):
    """用阶段 05–07 的实测结果校验 BI 导出仍遵循原业务口径。"""
    tables = ROOT / "outputs/tables"
    reference = records(directory / "08_powerbi_reference.csv", "period_scope")
    baselines = [
        ("05_business_summary", {"orders": "all_status_orders", "business_orders": "business_orders",
                                 "buying_customers": "buying_customers", "merchandise_amount": "merchandise_amount"}),
        ("06_delivery_summary", {"delivered_orders": "delivered_orders", "valid_delivery": "delivery_valid_orders",
                                 "valid_promise": "promise_valid_orders", "late_orders": "late_orders"}),
        ("07_rating_summary", {"rated_orders": "rated_orders", "good_orders": "good_orders", "bad_orders": "bad_orders"}),
    ]
    for name, fields in baselines:
        baseline = records(tables / (name + ".csv"), "window_scope")
        for scope, row in reference.items():
            if any(Decimal(row[bi]) != Decimal(baseline[scope][original]) for bi, original in fields.items()):
                raise RuntimeError("BI 指标与既有 SQL 基准不一致：" + name + " / " + scope)
    route = records(directory / "08_powerbi_route_check.csv", "route_group")
    baseline = records(tables / "06_delivery_by_route.csv", "route_group")
    if route.keys() != baseline.keys() or any(
            (row["orders"], row["valid_promise"], row["late_orders"]) !=
            (baseline[group]["all_status_orders"], baseline[group]["promise_valid_orders"], baseline[group]["late_orders"])
            for group, row in route.items()):
        raise RuntimeError("BI 路线分组与阶段 06 基准不一致")


def build(args):
    command = [args.mysql] + args.mysql_arg + ["--default-character-set=utf8mb4", "--batch", "--binary-mode"]
    work = ROOT / ".mysql-work"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=str(work)) as temporary:
        directory = Path(temporary)
        sql_path = directory / "bi.sql"
        with sql_path.open("w", encoding="utf-8", newline="\n") as target:
            inputs = load_models(target)
            for line in (ROOT / "sql/08_powerbi_preparation.sql").read_text(encoding="utf-8").splitlines():
                result = re.fullmatch(r"-- export: ([a-z0-9_]+)", line)
                if result:
                    target.write("SELECT '{}' AS __olist_result__;\n".format(result[1]))
                target.write(line + "\n")
        names = ["08_powerbi_validation", "08_powerbi_reference", "08_powerbi_route_check",
                 "08_peak_route_diagnostic", "order_analysis_bi"]
        output_path = directory / "results.tsv"
        print("执行 MySQL BI 派生与校验", flush=True)
        with output_path.open("wb") as output:
            run_mysql(command, sql_path, output)
        stage_results(output_path, names, directory)
        checks = read_result(directory, "08_powerbi_validation")
        if not checks or any(observed != expected for _, observed, expected in checks):
            raise RuntimeError("BI 数据未通过 SQL 校验：" + str(checks))
        verify_baselines(directory)
        if any(csv_digest(path) != digest for path, digest in inputs.items()):
            raise RuntimeError("验证期间模型 CSV 内容发生改动")
        for name in names:
            target = "dashboard/powerbi/data" if name == "order_analysis_bi" else "outputs/tables"
            publish_csv(directory / (name + ".csv"), ROOT / target / (name + ".csv"))
        print("BI CSV、SQL 校验结果和交叉核对基准已导出", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mysql", default=os.environ.get("OLIST_MYSQL", "mysql"), help="mysql.exe 路径")
    parser.add_argument("--mysql-arg", action="append", default=[], help="可重复传入客户端参数，使用 --mysql-arg=参数")
    parser.add_argument("--isolated", action="store_true", help="使用 Windows 本地临时实例")
    arguments = parser.parse_args()
    if arguments.isolated:
        with isolated_mysql(arguments):
            build(arguments)
    else:
        build(arguments)
