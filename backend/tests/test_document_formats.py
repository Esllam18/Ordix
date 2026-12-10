from io import BytesIO
from zipfile import ZipFile
import pytest
from PIL import Image
from app.modules.documents.domain import validate_file, DocumentInvalid
from app.modules.documents.office import DOCX, XLSX, MAIN
from app.modules.documents.pdf_preview import pdf_preview


def package(media, extra=None):
    output = BytesIO()
    main, kind = MAIN[media]
    with ZipFile(output, "w") as z:
        z.writestr("[Content_Types].xml", '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/' + main + '" ContentType="' + kind + '"/></Types>')
        z.writestr("_rels/.rels", "<Relationships/>")
        z.writestr(main, "<document/>")
        if extra:
            z.writestr(extra, b"test")
    return output.getvalue()


@pytest.mark.parametrize("filename,media", [("test.docx", DOCX), ("test.xlsx", XLSX)])
def test_office_package(filename, media):
    assert validate_file(filename, package(media)) == media
    for data in (b"not a zip", package(media, "../bad"), package(media, "word/vbaProject.bin")):
        with pytest.raises(DocumentInvalid):
            validate_file(filename, data)


def test_pdf_first_page():
    pdf = BytesIO()
    Image.new("RGB", (320, 200), "white").save(pdf, format="PDF")
    result = pdf_preview(pdf.getvalue())
    with Image.open(BytesIO(result)) as image:
        assert image.format == "JPEG"
        assert max(image.size) <= 1600
    with pytest.raises(DocumentInvalid):
        pdf_preview(b"%PDF-1.7 broken")
