"""Local-only PDF raster worker. Input on stdin, JPEG output on stdout."""
import math
import sys
from io import BytesIO

import pypdfium2 as pdfium


def render_first_page(data: bytes) -> bytes:
    with pdfium.PdfDocument(data) as document:
        if not 1 <= len(document) <= 1000:
            raise ValueError("Unsupported page count")
        page = document[0]
        try:
            width, height = page.get_size()
            if not all(math.isfinite(v) and 1 <= v <= 20000 for v in (width, height)):
                raise ValueError("Unsupported page dimensions")
            scale = min(2.0, 1599 / max(width, height))
            bitmap = page.render(scale=scale, may_draw_forms=False, draw_annots=False)
            try:
                output = BytesIO()
                bitmap.to_pil().convert("RGB").save(output, format="JPEG", quality=85)
                return output.getvalue()
            finally:
                bitmap.close()
        finally:
            page.close()


if __name__ == "__main__":
    try:
        data = sys.stdin.buffer.read(10 * 1024 * 1024 + 1)
        if not 0 < len(data) <= 10 * 1024 * 1024:
            raise ValueError("Unsupported input size")
        sys.stdout.buffer.write(render_first_page(data))
    except Exception:
        sys.exit(1)
