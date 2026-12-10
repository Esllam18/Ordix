from io import BytesIO
from zipfile import ZipFile, ZIP_STORED
from uuid import uuid4
import pytest
from app.modules.documents.domain import validate_file, DocumentInvalid, upload_limit, MAX_BYTES, MAX_XLSX_BYTES
from app.modules.documents.office import XLSX, MAIN
from app.modules.documents.storage import LocalStorage


def workbook(size, extra="xl/worksheets/sheet1.xml"):
    out=BytesIO()
    main,kind=MAIN[XLSX]
    with ZipFile(out,"w",compression=ZIP_STORED) as z:
        z.writestr("[Content_Types].xml", '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/'+main+'" ContentType="'+kind+'"/></Types>')
        z.writestr("_rels/.rels","<Relationships/>")
        z.writestr(main,"<workbook/>")
        z.writestr(extra,b"x"*size)
    return out.getvalue()


def test_large_xlsx_structural_acceptance_and_storage(tmp_path):
    data=workbook(19*1024*1024)
    assert MAX_BYTES < len(data) < MAX_XLSX_BYTES
    assert validate_file("rates.XLSX",data)==XLSX
    org,obj=str(uuid4()),str(uuid4())
    store=LocalStorage(tmp_path)
    store.put(org,obj,data)
    assert store.read(org,obj)==data


def test_other_files_keep_original_bound():
    assert upload_limit("contract.pdf")==MAX_BYTES
    assert upload_limit("rates.XLSX")==MAX_XLSX_BYTES
    with pytest.raises(DocumentInvalid):
        validate_file("contract.pdf",b"%PDF-"+b"x"*MAX_BYTES)


def test_xlsx_cap_and_unsafe_member():
    with pytest.raises(DocumentInvalid):
        validate_file("rates.xlsx",workbook(MAX_XLSX_BYTES))
    with pytest.raises(DocumentInvalid):
        validate_file("rates.xlsx",workbook(1,"../unsafe"))
