import importlib.util
from pathlib import Path

_path = Path(__file__).parents[2] / "python" / "finops" / "untagged_resource_groups.py"
_spec = importlib.util.spec_from_file_location("untagged", _path)
untagged = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(untagged)


def test_query_has_a_condition_per_tag():
    q = untagged.build_query(["Owner", "Application"])
    assert "tags['Owner']" in q
    assert "tags['Application']" in q
    assert " or " in q


def test_missing_tags_handles_none_and_blank_values():
    assert untagged.missing_tags(None, ["Owner"]) == ["Owner"]
    assert untagged.missing_tags({"Owner": "  "}, ["Owner"]) == ["Owner"]
    assert untagged.missing_tags({"Owner": "team@example.com"}, ["Owner", "CostCenter"]) == ["CostCenter"]
