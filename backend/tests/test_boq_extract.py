from io import BytesIO
from zipfile import ZipFile
import pytest
from app.modules.contracts.boq_extract import preview,BoqInvalid,NS,REL,PKG


def workbook():
    n=NS[1:-1]; r=REL[1:-1]; p=PKG[1:-1]
    stream=BytesIO()
    with ZipFile(stream,"w") as z:
        z.writestr("xl/workbook.xml",f'<workbook xmlns="{n}" xmlns:r="{r}"><sheets><sheet name="Rates" r:id="r1"/></sheets></workbook>')
        z.writestr("xl/_rels/workbook.xml.rels",f'<Relationships xmlns="{p}"><Relationship Id="r1" Type="{r}/worksheet" Target="worksheets/sheet1.xml"/></Relationships>')
        z.writestr("xl/worksheets/sheet1.xml",f'<worksheet xmlns="{n}"><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>001-2</t></is></c><c r="B1" t="inlineStr"><is><t>Test</t></is></c><c r="C1" t="inlineStr"><is><t>m</t></is></c><c r="E1"><v>14</v></c><c r="F1"><f>D1*E1</f><v>0</v></c></row><row r="2"><c r="D2"><v>0</v></c></row></sheetData></worksheet>')
    return stream.getvalue()


def test_preview_preserves_code_blank_zero_and_formula_flag():
    data=workbook()
    assert preview(data)["sheets"][0]["name"]=="Rates"
    a,b=preview(data,"Rates",1,2)["rows"]
    assert a["code"]=="001-2" and a["quantity"] is None and a["rate"]=="14"
    assert "total_cached_formula" in a["issues"] and a["candidate"]
    assert b["quantity"]=="0"


def test_explicit_selection_and_limits():
    with pytest.raises(BoqInvalid):
        preview(workbook(),"Other")
    with pytest.raises(BoqInvalid):
        preview(workbook(),"Rates",1,1001)
    with pytest.raises(BoqInvalid):
        preview(workbook(),"Rates",columns=dict(code="A",description="A",unit="C",quantity="D",rate="E",total="F"))
