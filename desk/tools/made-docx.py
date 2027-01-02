#!/usr/bin/env python3
"""A made-up .docx for the checks of Writer, as another program would write one, and a plain reading of one.

made-docx.py FILE short|N   writes it: a short report with styles, a list and a table, or N paragraphs
made-docx.py FILE read      prints a line for each paragraph: its style, then its runs (b bold, i italic, u underline)
"""

import re
import sys
import zipfile

W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
HEAD = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'


def run(text, ways=""):
    return f'<w:r><w:rPr>{ways}</w:rPr><w:t xml:space="preserve">{text}</w:t></w:r>'


def para(runs, style="", more=""):
    said = f'<w:pStyle w:val="{style}"/>' if style else ""
    return f"<w:p><w:pPr>{said}{more}</w:pPr>{runs}</w:p>"


def cell(text):
    return f"<w:tc><w:p>{run(text)}</w:p></w:tc>"


def body(kind):
    if kind != "short":
        words = "Made-up words of a long document, enough of them that a paragraph runs over a few rows of the sheet. "
        out = []
        for i in range(int(kind)):
            out.append(para(run(f"Part {i}"), "Heading1") if i % 12 == 0 else para(run(f"{i}. " + words * 2)))
        return "".join(out)
    listed = '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="7"/></w:numPr>'
    return "".join(
        [
            para(run("Quarterly report"), "Title"),
            para(run("A made-up document with ") + run("bold", "<w:b/>") + run(" and ") + run("italic", "<w:i/>") + run(" words in one line.")),
            para(run("What was done"), "Heading1"),
            para(run("The first point of a numbered list"), more=listed),
            para(run("The second point, with ") + run("a red word", '<w:color w:val="C0362C"/>'), more=listed),
            para(run("A quoted line, as it was said."), "Quote"),
            para(run("Set in the middle."), more='<w:jc w:val="center"/>'),
            "<w:tbl><w:tr>" + cell("Thing") + cell("Count") + "</w:tr><w:tr>" + cell("Apples") + cell("12") + "</w:tr></w:tbl>",
            para(run("The last line.")),
        ]
    )


def write(file, kind):
    types = (
        HEAD
        + '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'
    )
    rels = HEAD + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
    numbering = (
        HEAD
        + f'<w:numbering {W}><w:abstractNum w:abstractNumId="4"><w:lvl w:ilvl="0"><w:numFmt w:val="decimal"/></w:lvl></w:abstractNum><w:num w:numId="7"><w:abstractNumId w:val="4"/></w:num></w:numbering>'
    )
    document = f"{HEAD}<w:document {W}><w:body>{body(kind)}<w:sectPr/></w:body></w:document>"
    with zipfile.ZipFile(file, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", types)
        z.writestr("_rels/.rels", rels)
        z.writestr("word/document.xml", document)
        z.writestr("word/numbering.xml", numbering)


def read(file):
    with zipfile.ZipFile(file) as z:
        text = z.read("word/document.xml").decode()
    for p in re.findall(r"<w:p>(.*?)</w:p>", text, re.S):
        style = re.search(r'<w:pStyle w:val="([^"]*)"', p)
        runs = []
        for r in re.findall(r"<w:r>(.*?)</w:r>", p, re.S):
            ways = "".join(w for w in "biu" if re.search(rf"<w:{w}( w:val=\"single\")?/>", r))
            words = "".join(re.findall(r"<w:t[^>]*>([^<]*)</w:t>", r))
            runs.append(f"{ways}'{words}'")
        print(style.group(1) if style else "Normal", " ".join(runs))


if sys.argv[2] == "read":
    read(sys.argv[1])
else:
    write(sys.argv[1], sys.argv[2])
