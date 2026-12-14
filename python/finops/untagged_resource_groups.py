"""List resource groups that are missing required tags.

Python version of powershell/governance/Get-UntaggedResourceGroup.ps1, for teams that
run their automation in Python. Uses Azure Resource Graph, so it covers every
subscription the identity can read in one query.

Authentication uses DefaultAzureCredential: Azure CLI login locally, managed identity
or workload identity in a pipeline.

Usage:
    pip install -r python/requirements.txt
    az login
    python python/finops/untagged_resource_groups.py --tag Owner --tag CostCenter --csv out.csv

Author: Darius James
Blog post: https://cloudwithdarius.de/blog/tagging-that-survives-real-teams/
"""

from __future__ import annotations

import argparse
import csv
import sys
from collections.abc import Iterator

DEFAULT_TAGS = ["Owner", "CostCenter", "Environment"]


def build_query(tags: list[str]) -> str:
    conditions = " or ".join(f"isempty(tostring(tags['{t}']))" for t in tags)
    return (
        "resourcecontainers\n"
        "| where type == 'microsoft.resources/subscriptions/resourcegroups'\n"
        f"| where {conditions}\n"
        "| project subscriptionId, resourceGroup, location, tags\n"
        "| order by subscriptionId asc, resourceGroup asc"
    )


def missing_tags(row_tags: dict | None, required: list[str]) -> list[str]:
    row_tags = row_tags or {}
    return [t for t in required if not str(row_tags.get(t) or "").strip()]


def query_rows(query: str, management_group: str | None) -> Iterator[dict]:
    from azure.identity import DefaultAzureCredential
    from azure.mgmt.resourcegraph import ResourceGraphClient
    from azure.mgmt.resourcegraph.models import QueryRequest, QueryRequestOptions

    client = ResourceGraphClient(DefaultAzureCredential())
    skip_token = None
    while True:
        request = QueryRequest(
            query=query,
            management_groups=[management_group] if management_group else None,
            options=QueryRequestOptions(result_format="objectArray", top=1000, skip_token=skip_token),
        )
        response = client.resources(request)
        yield from response.data
        skip_token = response.skip_token
        if not skip_token:
            break


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--tag", action="append", dest="tags", help="Required tag (repeatable)")
    parser.add_argument("--management-group", help="Limit the query to one management group")
    parser.add_argument("--csv", help="Write results to this CSV file")
    args = parser.parse_args(argv)

    tags = args.tags or DEFAULT_TAGS
    results = [
        {
            "subscriptionId": row["subscriptionId"],
            "resourceGroup": row["resourceGroup"],
            "location": row["location"],
            "missingTags": ", ".join(missing_tags(row.get("tags"), tags)),
        }
        for row in query_rows(build_query(tags), args.management_group)
    ]

    if args.csv:
        with open(args.csv, "w", newline="", encoding="utf-8") as fh:
            writer = csv.DictWriter(
                fh, fieldnames=["subscriptionId", "resourceGroup", "location", "missingTags"]
            )
            writer.writeheader()
            writer.writerows(results)

    for r in results:
        print(f"{r['subscriptionId']}  {r['resourceGroup']:<40} missing: {r['missingTags']}")
    print(f"\n{len(results)} resource group(s) missing required tags.", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
