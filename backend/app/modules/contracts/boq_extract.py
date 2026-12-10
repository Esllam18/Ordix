"""Bounded read-only XLSX preview; no formula execution or style-based guessing."""
from io import BytesIO
from zipfile import ZipFile, BadZipFile
from posixpath import normpath, join
from re import fullmatch
from decimal import Decimal, InvalidOperation
from defusedxml.ElementTree import fromstring, iterparse
from defusedxml.common import DefusedXmlException
from xml.etree.ElementTree import ParseError

NS="{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
REL="{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
PKG="{http://schemas.openxmlformats.org/package/2006/relationships}"
MIB=1024*1024


class BoqInvalid(ValueError):
    pass


class LimitedReader:
    def __init__(self, stream, limit):
        self.stream=stream
        self.remaining=limit

    def read(self, size=-1):
        n=self.remaining+1 if size<0 else min(size,self.remaining+1)
        data=self.stream.read(n)
        self.remaining-=len(data)
        if self.remaining<0:
            raise BoqInvalid("XML read limit exceeded")
        return data


def read_small(z,path,limit=2*MIB):
    with z.open(path) as stream:
        return fromstring(LimitedReader(stream,limit).read())


def sheets(z):
    rels=read_small(z,"xl/_rels/workbook.xml.rels")
    targets={}
    for r in rels.findall(PKG+"Relationship"):
        if not r.get("Type","").endswith("/worksheet") or r.get("TargetMode")=="External":
            continue
        target=r.get("Target","")
        path=normpath(target.lstrip("/") if target.startswith("/") else join("xl",target))
        if not path.startswith("xl/worksheets/") or not path.endswith(".xml") or path not in z.namelist():
            raise BoqInvalid("Unsupported worksheet path")
        targets[r.get("Id")]=path
    book=read_small(z,"xl/workbook.xml")
    result=[]
    for item in book.findall(NS+"sheets/"+NS+"sheet"):
        path=targets.get(item.get(REL+"id"))
        if path:
            result.append({"name":item.get("name"),"path":path,"state":item.get("state","visible")})
    if not result or len(result)>200:
        raise BoqInvalid("Unsupported worksheet count")
    return result


def string_table(z):
    if "xl/sharedStrings.xml" not in z.namelist():
        return []
    root=read_small(z,"xl/sharedStrings.xml",8*MIB)
    values=[]
    for item in root.findall(NS+"si"):
        value="".join(t.text or "" for t in item.iter(NS+"t"))
        if len(value)>32767 or len(values)>=100000:
            raise BoqInvalid("Shared string limit exceeded")
        values.append(value)
    return values


def cell_value(c,strings):
    kind=c.get("t","n")
    raw=c.findtext(NS+"v")
    formula=c.find(NS+"f") is not None
    if kind=="inlineStr":
        raw="".join(t.text or "" for t in c.iter(NS+"t"))
    elif kind=="s" and raw is not None:
        i=int(raw)
        if not 0<=i<len(strings):
            raise BoqInvalid("Invalid string index")
        raw=strings[i]
    return {"text":raw,"kind":kind,"cached_formula":formula}


def number(cell):
    if not cell or cell["text"] is None or not cell["text"].strip():
        return None
    if cell["kind"] in ("e","b","d"):
        raise ValueError("Not a quantity")
    if len(cell["text"])>128:
        raise ValueError("Numeric text too long")
    try:
        x=Decimal(cell["text"].strip())
        if not x.is_finite() or x<0 or x>=Decimal("10000000000000000") or not -8 <= x.as_tuple().exponent <= 16:
            raise ValueError("Unsupported precision or range")
        return format(x,"f")
    except InvalidOperation:
        raise ValueError("Not a numeric value") from None


def preview(data, sheet=None, first=1, last=30, columns=None):
    if not 0<len(data)<=32*MIB or not 1<=first<=last<=100000 or last-first>=1000:
        raise BoqInvalid("Preview range outside limits")
    columns=columns or {"code":"A","description":"B","unit":"C","quantity":"D","rate":"E","total":"F"}
    if set(columns)!={"code","description","unit","quantity","rate","total"} or len(set(columns.values()))!=6 or any(not fullmatch("[A-Z]{1,3}",v) for v in columns.values()):
        raise BoqInvalid("Invalid column mapping")
    try:
        with ZipFile(BytesIO(data)) as z:
            names=z.namelist()
            if len(names)>2000 or len(names)!=len(set(names)):
                raise BoqInvalid("Invalid ZIP members")
            catalog=sheets(z)
            result={"sheets":[{k:v for k,v in x.items() if k!="path"} for x in catalog],"sheet":sheet,"rows":[]}
            if sheet is None:
                return result
            selected=[x for x in catalog if x["name"]==sheet]
            if len(selected)!=1:
                raise BoqInvalid("Choose an exact worksheet")
            strings=string_table(z)
            with z.open(selected[0]["path"]) as stream:
                stack=[]
                prior=0
                for event,el in iterparse(LimitedReader(stream,64*MIB),events=("start","end")):
                    if event=="start":
                        stack.append(el)
                        continue
                    if el.tag==NS+"row":
                        idx=int(el.get("r","0"))
                        if idx<=prior:
                            raise BoqInvalid("Unordered worksheet rows")
                        prior=idx
                        if idx>last:
                            break
                        if idx>=first:
                            cells={}
                            for c in el.findall(NS+"c"):
                                ref=c.get("r","")
                                col=ref.rstrip("0123456789")
                                if col in columns.values():
                                    if col in cells:
                                        raise BoqInvalid("Duplicate cell")
                                    cells[col]=cell_value(c,strings)
                            mapped={k:cells.get(v) for k,v in columns.items()}
                            if any(x and (x["text"] is not None or x["cached_formula"]) for x in mapped.values()):
                                issues=[]
                                def val(k):
                                    cell=mapped[k]
                                    if cell and cell["cached_formula"]:
                                        issues.append(k+"_cached_formula")
                                    try:
                                        return number(cell)
                                    except ValueError:
                                        issues.append(k+"_invalid")
                                        return None
                                def txt(k):
                                    cell=mapped[k]
                                    return cell["text"] if cell else None
                                code=txt("code")
                                qty,rate,total=val("quantity"),val("rate"),val("total")
                                if mapped["code"] and mapped["code"]["kind"] not in ("s","inlineStr","str"):
                                    issues.append("code_not_text")
                                if mapped["code"] and mapped["code"]["cached_formula"]:
                                    issues.append("code_cached_formula")
                                if qty is None and "quantity_invalid" not in issues:
                                    issues.append("quantity_missing")
                                if rate is None and "rate_invalid" not in issues:
                                    issues.append("rate_missing")
                                candidate=bool(code and txt("unit") and txt("description") and (qty is not None or rate is not None))
                                if candidate and qty is not None and rate is not None and total is not None and Decimal(qty)*Decimal(rate)!=Decimal(total):
                                    issues.append("total_difference")
                                description=txt("description")
                                result["rows"].append({"row":idx,"code":code,"description":description[:2000] if description else description,
                                    "description_truncated":bool(description and len(description)>2000),
                                    "unit":txt("unit"),"quantity":qty,"rate":rate,"source_total":total,
                                    "candidate":candidate,"issues":issues,
                                    "raw_invalid":{k:(txt(k) or "")[:128] for k in ("quantity","rate","total") if k+"_invalid" in issues}})
                        if len(stack)>1:
                            stack[-2].remove(el)
                        el.clear()
                    stack.pop()
            return result
    except (BadZipFile,KeyError,ValueError,TypeError,ParseError,DefusedXmlException,OverflowError) as exc:
        if isinstance(exc,BoqInvalid):
            raise
        raise BoqInvalid("Workbook cannot be safely previewed") from None
