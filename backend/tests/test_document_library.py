import pytest

from app.modules.documents.domain import DocumentInvalid
from app.modules.documents.library import folder_name


@pytest.mark.parametrize("name", ["", "  ", ".", "..", "a/b", "a\\b", "a\n b", "x" * 101])
def test_invalid_folder_names(name):
    with pytest.raises(DocumentInvalid):
        folder_name(name)


def test_folder_name_supports_arabic():
    assert folder_name("  مستندات المشروع  ") == "مستندات المشروع"
