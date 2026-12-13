# Python

Scripts using the Azure SDK for Python. Authentication goes through `DefaultAzureCredential`,
so `az login` works locally and managed or workload identity works in pipelines.

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r python/requirements.txt
az login
python python/finops/untagged_resource_groups.py --csv untagged.csv
```

| Script | Purpose |
| --- | --- |
| [`finops/untagged_resource_groups.py`](finops/untagged_resource_groups.py) | Resource groups missing required tags, via Resource Graph |
