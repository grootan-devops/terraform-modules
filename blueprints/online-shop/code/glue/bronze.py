"""Read the new files of landing/ and keep every record as it came, with the time of loading.

Bookmarks remember which files were read, so each file comes in once.
"""

import sys

from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.sql import SparkSession
from pyspark.sql import functions as f

args = getResolvedOptions(sys.argv, ["JOB_NAME", "landing"])
spark = SparkSession.builder.getOrCreate()
glue = GlueContext(spark.sparkContext)
job = Job(glue)
job.init(args["JOB_NAME"], args)

for kind in ("events", "clicks"):
    records = glue.create_dynamic_frame.from_options(
        "s3", {"paths": [f"{args['landing']}{kind}/"], "recurse": True}, format="json", transformation_ctx=kind,
    ).toDF()
    if records.isEmpty():
        continue
    rows = records.select(f.to_json(f.struct("*")).alias("raw"), f.current_timestamp().alias("loaded_at"))
    table = f"lake.bronze.{kind}"
    if spark.catalog.tableExists(table):
        rows.writeTo(table).append()
    else:
        rows.writeTo(table).create()

job.commit()
