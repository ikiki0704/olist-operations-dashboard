"""导入九张原始表，运行 MySQL 探索、清洗、建模及业务分析，导出 UTF-8 CSV。"""

import argparse
from collections import defaultdict
from contextlib import contextmanager
import csv
from decimal import Decimal
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]
SCHEMA = "olist_portfolio"
ID = "CHAR(32)"
ZIP = "CHAR(5)"
MONEY = "DECIMAL(14,2)"
SCHEMAS = {
    "customers": ("customer_id", "customer_unique_id", "customer_zip_code_prefix", "customer_city", "customer_state"),
    "geolocation": ("geolocation_zip_code_prefix", "geolocation_lat", "geolocation_lng", "geolocation_city", "geolocation_state"),
    "orders": ("order_id", "customer_id", "order_status", "order_purchase_timestamp", "order_approved_at", "order_delivered_carrier_date", "order_delivered_customer_date", "order_estimated_delivery_date"),
    "order_items": ("order_id", "order_item_id", "product_id", "seller_id", "shipping_limit_date", "price", "freight_value"),
    "order_payments": ("order_id", "payment_sequential", "payment_type", "payment_installments", "payment_value"),
    "order_reviews": ("review_id", "order_id", "review_score", "review_comment_title", "review_comment_message", "review_creation_date", "review_answer_timestamp"),
    "products": ("product_id", "product_category_name", "product_name_lenght", "product_description_lenght", "product_photos_qty", "product_weight_g", "product_length_cm", "product_height_cm", "product_width_cm"),
    "sellers": ("seller_id", "seller_zip_code_prefix", "seller_city", "seller_state"),
    "category_translation": ("product_category_name", "product_category_name_english"),
}
TYPES = {
    "customers": (ID, ID, ZIP, "VARCHAR(120)", "CHAR(2)"),
    "geolocation": (ZIP, "DECIMAL(30,20)", "DECIMAL(30,20)", "VARCHAR(120)", "CHAR(2)"),
    "orders": (ID, ID, "VARCHAR(32)") + ("DATETIME",) * 5,
    "order_items": (ID, "INT", ID, ID, "DATETIME", MONEY, MONEY),
    "order_payments": (ID, "INT", "VARCHAR(32)", "INT", MONEY),
    "order_reviews": (ID, ID, "INT", "TEXT", "TEXT", "DATETIME", "DATETIME"),
    "products": (ID, "VARCHAR(120)") + ("INT",) * 7,
    "sellers": (ID, ZIP, "VARCHAR(120)", "CHAR(2)"),
    "category_translation": ("VARCHAR(120)", "VARCHAR(120)"),
}
INDEXES = {
    "customers": ("customer_id", "customer_unique_id", "customer_zip_code_prefix"),
    "geolocation": ("geolocation_zip_code_prefix",),
    "orders": ("order_id", "customer_id", "order_purchase_timestamp"),
    "order_items": ("order_id", "product_id", "seller_id"),
    "order_payments": ("order_id",),
    "order_reviews": ("order_id", "review_id"),
    "products": ("product_id", "product_category_name"),
    "sellers": ("seller_id", "seller_zip_code_prefix"),
    "category_translation": ("product_category_name",),
}
PHASES = ("01_data_exploration.sql", "02_data_quality.sql", "03_data_cleaning.sql",
          "04_data_modeling.sql", "05_business_performance.sql", "06_delivery_analysis.sql",
          "07_customer_experience.sql")
MODEL_EXPORTS = {"order_analysis", "item_analysis"}


def source_file(table):
    name = ("product_category_name_translation.csv" if table == "category_translation"
            else "olist_{}_dataset.csv".format(table))
    return ROOT / "data" / "raw" / name


def csv_digest(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def sql_value(value, field_type):
    if value == "":
        return "NULL"
    # 产品尺寸在源 CSV 中也可能写成 10.0，确认整数语义并保持严格导入。
    if field_type in ("INT", "BIGINT"):
        if not re.fullmatch(r"-?[0-9]+(?:\.0+)?", value):
            raise ValueError("非整数字段值：" + value)
        return value.split(".", 1)[0]
    if field_type.startswith("DECIMAL"):
        scale = int(field_type.split(",")[1][:-1])
        if (not re.fullmatch(r"-?[0-9]+(?:\.[0-9]+)?", value)
                or len(value.partition(".")[2].rstrip("0")) > scale):
            raise ValueError("无法无损导入数值：" + value)
        return value
    return "CONVERT(X'{}' USING utf8mb4)".format(value.encode("utf-8").hex())


def build_import(target):
    target.write("CREATE DATABASE IF NOT EXISTS `{}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin;\nUSE `{}`;\n".format(SCHEMA, SCHEMA))
    target.write("SET SESSION sql_mode = 'STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ONLY_FULL_GROUP_BY';\n")
    manifest = []
    for table, columns in SCHEMAS.items():
        path = source_file(table)
        start_digest = csv_digest(path)
        fields = ["`{}` {}".format(c, t) for c, t in zip(columns, TYPES[table])]
        indexes = ["KEY (`{}`)".format(c) for c in INDEXES[table]]
        target.write("DROP TABLE IF EXISTS raw_{0};\nCREATE TABLE raw_{0} (source_row INT PRIMARY KEY,{1});\n".format(table, ",".join(fields + indexes)))
        with path.open(encoding="utf-8-sig", newline="") as source:
            reader = csv.reader(source, strict=True)
            if tuple(next(reader)) != columns:
                raise ValueError("源文件表头与约定不符：" + path.name)
            batch = []
            row_number = 0
            for row_number, row in enumerate(reader, 1):
                if len(row) != len(columns):
                    raise ValueError("{} 第 {} 条数据列数错误".format(path.name, row_number))
                values = [sql_value(v, t) for v, t in zip(row, TYPES[table])]
                batch.append("({},{} )".format(row_number, ",".join(values)))
                if len(batch) == 500:
                    target.write("INSERT INTO raw_{} VALUES {};\n".format(table, ",".join(batch)))
                    batch.clear()
            if batch:
                target.write("INSERT INTO raw_{} VALUES {};\n".format(table, ",".join(batch)))
        if csv_digest(path) != start_digest:
            raise ValueError("导入时源文件发生变化：" + path.name)
        manifest.append((table, path.name, row_number, len(columns), start_digest))
    return manifest


def run_mysql(command, sql_file, output=None):
    with sql_file.open("rb") as source:
        subprocess.run(command, stdin=source, stdout=output, check=True)


def write_csv(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(".csv.tmp")
    with temporary.open("w", encoding="utf-8-sig", newline="") as target:
        csv.writer(target).writerows(rows)
    temporary.replace(path)


def publish_csv(source, destination):
    if (destination.is_file() and source.stat().st_size == destination.stat().st_size
            and csv_digest(source) == csv_digest(destination)):
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(prefix=destination.stem + "-", suffix=".tmp",
                                     dir=str(destination.parent), delete=False) as target:
        temporary = Path(target.name)
    try:
        shutil.copyfile(source, temporary)
        for delay in (0.25, 0.5, 1.0, 2.0):
            try:
                temporary.replace(destination)
                return
            except PermissionError:
                time.sleep(delay)
        temporary.replace(destination)
    finally:
        if temporary.exists():
            temporary.unlink()


def decode_mysql_cell(cell):
    if cell == "NULL":
        return ""
    if "\\" not in cell:
        return cell
    escapes = {"0": "\0", "n": "\n", "t": "\t", "\\": "\\"}
    return re.sub(r"\\([0nt\\])", lambda match: escapes[match.group(1)], cell)


def stage_results(path, names, directory):
    marker = "__olist_result__"
    results = []
    target = None
    with path.open(encoding="utf-8", newline="") as source:
        try:
            for line in source:
                cells = line.rstrip("\n").rstrip("\r").split("\t")
                if cells == [marker]:
                    if target is not None:
                        target.close()
                    name = next(source).strip()
                    if len(results) >= len(names) or name != names[len(results)]:
                        raise RuntimeError("意外的 SQL 结果名：" + name)
                    results.append(name)
                    target = (directory / (name + ".csv")).open("w", encoding="utf-8-sig", newline="")
                    writer = csv.writer(target)
                    header = next(source).rstrip("\n").rstrip("\r").split("\t")
                    if header == [marker] or not any(header):
                        raise RuntimeError("SQL 结果缺少表头：" + name)
                    writer.writerow(header)
                    field_count = len(header)
                else:
                    if target is None or len(cells) != field_count:
                        raise RuntimeError("SQL 结果列数错误")
                    writer.writerow(decode_mysql_cell(cell) for cell in cells)
        finally:
            if target is not None:
                target.close()
    if results != names:
        raise RuntimeError("SQL 输出与导出清单不一致：{}".format(results))


def read_result(directory, name):
    with (directory / (name + ".csv")).open(encoding="utf-8-sig", newline="") as source:
        reader = csv.reader(source)
        next(reader)
        return list(reader)


def validate_business_exports(directory):
    def records(name):
        with (directory / (name + ".csv")).open(encoding="utf-8-sig", newline="") as source:
            return list(csv.DictReader(source))

    def total(rows, field):
        return sum(Decimal(row[field]) for row in rows)

    main = next(r for r in records("05_business_summary") if r["window_scope"] == "main_window")
    amount = Decimal(main["merchandise_amount"])
    for name in ("05_business_monthly", "05_category_pareto", "05_state_performance"):
        if total(records(name), "merchandise_amount") != amount:
            raise RuntimeError("主窗交易金额未对平：" + name)

    changes = defaultdict(Decimal)
    for row in records("05_anomaly_segment_changes"):
        changes[row["purchase_month"], row["dimension"]] += Decimal(row["merchandise_delta"])
    for row in records("05_anomaly_bridge"):
        month = row["purchase_month"]
        delta = Decimal(row["merchandise_delta"])
        if abs(Decimal(row["rounding_gap"])) > Decimal("0.02") or any(
                changes[month, dimension] != delta for dimension in ("category", "customer_state")):
            raise RuntimeError("异动拆解未对平：" + month)

    by_promise = records("07_rating_by_promise")
    by_delay = records("07_rating_by_delay_days")
    for field in ("promise_valid_orders", "rated_orders", "bad_review_orders"):
        if total(by_promise, field) != total(by_delay, field):
            raise RuntimeError("评价分桶未对平：" + field)


def run(args):
    command = [args.mysql, "--default-character-set=utf8mb4", "--batch", "--binary-mode"]
    command[1:1] = args.mysql_arg
    work = ROOT / ".mysql-work"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=str(work)) as temporary:
        stage_dir = Path(temporary)
        stage = stage_dir / "input.sql"
        with stage.open("w", encoding="utf-8", newline="\n") as target:
            manifest = build_import(target)
        print("导入九张原始表", flush=True)
        run_mysql(command, stage)
        names = []
        with stage.open("w", encoding="utf-8", newline="\n") as target:
            target.write("USE `{}`;\n".format(SCHEMA))
            for filename in PHASES[:args.through]:
                for line in (ROOT / "sql" / filename).read_text(encoding="utf-8").splitlines():
                    result = re.fullmatch(r"-- export: ([a-z0-9_]+)", line)
                    if result:
                        name = result.group(1)
                        names.append(name)
                        target.write("SELECT '{}' AS __olist_result__;\n".format(name))
                    target.write(line + "\n")
        if len(set(names)) != len(names):
            raise ValueError("存在重复的导出文件名")
        result_path = stage_dir / "results.tsv"
        print("运行第 01 至 {:02d} 个 SQL 脚本".format(args.through), flush=True)
        with result_path.open("wb") as output:
            run_mysql(command, stage, output)
        stage_results(result_path, names, stage_dir)
        inventory = {r[0]: int(r[1]) for r in read_result(stage_dir, "01_table_inventory")}
        if inventory != {r[0]: r[2] for r in manifest}:
            raise RuntimeError("源 CSV 与 MySQL 表的行数不一致")
        actual_fields = {(table, int(position)): (name, field_type.lower())
                         for table, position, name, field_type in read_result(stage_dir, "01_field_inventory")}
        expected_fields = {(table, position): (name, field_type.lower())
                           for table, columns in SCHEMAS.items()
                           for position, (name, field_type) in enumerate(zip(columns, TYPES[table]), 1)}
        if actual_fields != expected_fields:
            raise RuntimeError("MySQL 字段定义与导入约定不一致")
        for name in ("03_cleaning_validation", "04_model_validation", "07_analysis_validation"):
            if name in names:
                checks = read_result(stage_dir, name)
                failures = [r for r in checks if r[1] != r[2]]
                if not checks or failures:
                    raise RuntimeError("{} 校验未通过：{}".format(name, failures))
        if args.through == 7:
            validate_business_exports(stage_dir)
        write_csv(ROOT / "outputs/tables/01_source_manifest.csv",
                  [("table_name", "csv_file", "source_rows", "source_columns", "sha256")] + manifest)
        for name in names:
            directory = "data/cleaned" if name.startswith("clean_") or name in MODEL_EXPORTS else "outputs/tables"
            target_dir = ROOT / directory
            filename = name + ".csv"
            publish_csv(stage_dir / filename, target_dir / filename)
        print("已导出 {} 份 CSV，源表和各阶段断言均已校验".format(len(names) + 1), flush=True)


@contextmanager
def isolated_mysql(args):
    """使用同一 MySQL 安装中的 Windows 服务端，运行一次临时共享内存实例。"""
    if os.name != "nt" or args.mysql_arg:
        raise ValueError("--isolated 需要 Windows 且不能与 --mysql-arg 同时使用")
    bin_directory = Path(args.mysql).resolve().parent
    if not (bin_directory / "mysqld.exe").is_file():
        raise ValueError("请用 --mysql 指定 MySQL Server 安装目录下的 mysql.exe")
    work = ROOT / ".mysql-work"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="mysql-", dir=str(work)) as temporary:
        directory = Path(temporary)
        memory_name = "Olist_" + directory.name.replace("-", "_")
        server_args = [str(bin_directory / "mysqld.exe"), "--no-defaults", "--console",
                       "--basedir=" + str(bin_directory.parent), "--datadir=" + str(directory / "data")]
        args.mysql_arg = ["--no-defaults", "--protocol=MEMORY",
                          "--shared-memory-base-name=" + memory_name, "--user=root"]
        with (directory / "mysql-error.log").open("w+b") as log:
            subprocess.run(server_args + ["--initialize-insecure"], stdout=log, stderr=log, check=True)
            server = subprocess.Popen(server_args + ["--skip-networking", "--mysqlx=OFF", "--shared-memory",
                                                     "--skip-log-bin", "--innodb-flush-log-at-trx-commit=2",
                                                     "--innodb-redo-log-capacity=256M",
                                                     "--shared-memory-base-name=" + memory_name], stdout=log, stderr=log)
            try:
                for _ in range(30):
                    if server.poll() is not None:
                        break
                    probe = subprocess.run([args.mysql] + args.mysql_arg + ["--execute=SELECT VERSION()"],
                                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    if probe.returncode == 0:
                        break
                    time.sleep(1)
                else:
                    raise RuntimeError("等待 MySQL 共享内存实例超时")
                if server.poll() is not None:
                    log.seek(0)
                    raise RuntimeError(log.read().decode("utf-8", errors="replace"))
                yield
            finally:
                if server.poll() is None:
                    try:
                        subprocess.run([str(bin_directory / "mysqladmin.exe")] + args.mysql_arg + ["shutdown"],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15)
                        server.wait(timeout=15)
                    except subprocess.TimeoutExpired:
                        server.terminate()
                        server.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mysql", default=os.environ.get("OLIST_MYSQL", "mysql"), help="mysql.exe 路径")
    parser.add_argument("--mysql-arg", action="append", default=[], help="可重复传入客户端参数，使用 --mysql-arg=参数")
    parser.add_argument("--isolated", action="store_true", help="使用 Windows 本地临时实例，无需连接现有服务")
    parser.add_argument("--through", type=int, choices=range(3, 8), default=7, help="执行至指定阶段，默认执行 01–07")
    arguments = parser.parse_args()
    if arguments.isolated:
        with isolated_mysql(arguments):
            run(arguments)
    else:
        run(arguments)
