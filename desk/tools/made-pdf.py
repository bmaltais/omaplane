"""Made-up PDFs for tools/viewer-pdf.sh: `made-pdf.py FOLDER` writes a report, a long one and damaged ones."""
import sys, random, zlib
def pdf(path, pages, words=True):
    objs=[b"<</Type/Catalog/Pages 2 0 R>>", None, b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>"]
    kids=[]
    rnd=random.Random(1)
    for n in range(1,pages+1):
        body=["BT /F 28 Tf 72 760 Td (Made-up report, page %d) Tj ET" % n, "BT /F 12 Tf 16 TL 72 720 Td"]
        for i in range(36):
            line=" ".join(rnd.choice("the quick brown fox jumps over a lazy dog near the quiet river bank".split()) for _ in range(11))
            if i==5: line="A marker word: aardvark number %d stands here." % n
            body.append("(%s) Tj T*" % line)
        body.append("ET")
        body.append("0.2 0.5 0.8 rg 72 60 %d 40 re f" % (60+(n%10)*40))
        c=zlib.compress("\n".join(body).encode())
        objs.append(b"<</Length %d/Filter/FlateDecode>>stream\n" % len(c) + c + b"\nendstream")
        cn=len(objs)
        box = "0 0 842 595" if n%7==0 else "0 0 595 842"
        if n%7==0:
            box="0 0 595 842"  # same size, turned
            rot="/Rotate 90"
        else: rot=""
        objs.append(("<</Type/Page/Parent 2 0 R/MediaBox[%s]%s/Resources<</Font<</F 3 0 R>>>>/Contents %d 0 R>>" % (box,rot,cn)).encode())
        kids.append("%d 0 R" % len(objs))
    objs[1]=("<</Type/Pages/Kids[%s]/Count %d>>" % (" ".join(kids), pages)).encode()
    out=bytearray(b"%PDF-1.7\n"); at=[]
    for i,o in enumerate(objs):
        at.append(len(out)); out+=b"%d 0 obj\n"%(i+1)+o+b"\nendobj\n"
    x=len(out); out+=b"xref\n0 %d\n0000000000 65535 f \n"%(len(objs)+1)
    for a in at: out+=b"%010d 00000 n \n"%a
    out+=b"trailer\n<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n"%(len(objs)+1,x)
    open(path,"wb").write(out)
    return bytes(out)
d=sys.argv[1]
good=pdf(d+"/report.pdf",12)
big=pdf(d+"/big.pdf",600)
open(d+"/cut.pdf","wb").write(good[:len(good)//3])
open(d+"/head.pdf","wb").write(good[:60])
r=random.Random(7); b=bytearray(good)
for _ in range(len(b)//3): b[r.randrange(9,len(b))]=r.randrange(256)
open(d+"/noise.pdf","wb").write(bytes(b))
open(d+"/notpdf.pdf","wb").write(b"not a pdf at all\n")
