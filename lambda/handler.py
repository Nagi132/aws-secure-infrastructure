
import boto3
from urllib.parse import unquote_plus

s3 = boto3.client("s3")


def lambda_handler(event, context):
    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = unquote_plus(record["s3"]["object"]["key"])

        if not key.startswith("input/"):
            continue

        response = s3.get_object(Bucket=bucket, Key=key)

        if response["ContentLength"] > 1048576:
            print("Skipped: file exceeds 1 MB")
            response["Body"].close()
            continue

        content = response["Body"].read().decode("utf-8")
        output = content.upper()
        output_key = "output/" + key.removeprefix("input/")

        s3.put_object(
            Bucket=bucket,
            Key=output_key,
            Body=output.encode("utf-8"),
            ContentType="text/plain"
        )

        print(f"Successfully processed {key}")

    return {"status": "complete"}
