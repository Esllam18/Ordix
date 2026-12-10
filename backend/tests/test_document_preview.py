from io import BytesIO

import pytest
from PIL import Image

from app.modules.documents.domain import DocumentInvalid
from app.modules.documents.preview import image_preview


def test_preview_is_bounded_and_transcoded():
    source = BytesIO()
    Image.new("RGBA", (2000, 1000), "red").save(source, format="PNG")
    result = image_preview(source.getvalue(), "image/png")
    with Image.open(BytesIO(result)) as image:
        assert image.format == "JPEG"
        assert image.size == (1600, 800)
        assert not image.getexif()


@pytest.mark.parametrize("data,media", [(b"%PDF-1.7", "application/pdf"), (b"broken", "image/png")])
def test_preview_rejects_other_or_broken_content(data, media):
    with pytest.raises(DocumentInvalid):
        image_preview(data, media)
