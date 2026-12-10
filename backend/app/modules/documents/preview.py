"""Bounded image-only preview; never serve original image bytes inline."""
from io import BytesIO
from PIL import Image, UnidentifiedImageError
from .domain import DocumentInvalid

MAX_PIXELS = 16_000_000


def image_preview(data: bytes, media_type: str) -> bytes:
    formats = {"image/png": "PNG", "image/jpeg": "JPEG"}
    if media_type not in formats:
        raise DocumentInvalid()
    try:
        with Image.open(BytesIO(data), formats=[formats[media_type]]) as image:
            width, height = image.size
            if width <= 0 or height <= 0 or width * height > MAX_PIXELS:
                raise DocumentInvalid()
            if getattr(image, "n_frames", 1) != 1:
                raise DocumentInvalid()
            image.thumbnail((1600, 1600))
            clean = image.convert("RGB")
            # Explicitly create fresh pixel-only image, without metadata.
            output = BytesIO()
            stripped = Image.new("RGB", clean.size)
            stripped.paste(clean)
            stripped.save(output, format="JPEG", quality=82)
            return output.getvalue()
    except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError):
        raise DocumentInvalid() from None
