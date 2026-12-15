"""Build the illustrated, bookmarked MyScheme usage guide from audited chapters.

Requires reportlab and markdown-it-py. Use PyMuPDF/Poppler to render and review
the generated PDF before delivery. This tool is not part of the C64 runtime.
"""
from pathlib import Path
import html
import json
import re
import hashlib
from markdown_it import MarkdownIt
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    BaseDocTemplate, Frame, PageTemplate, Paragraph, Spacer, PageBreak,
    LongTable, TableStyle, Flowable, Image, KeepTogether,
)
from reportlab.platypus.tableofcontents import TableOfContents

ROOT = Path(__file__).resolve().parents[1]
IMAGE_METADATA = json.loads((ROOT/'build/myscheme-image.json').read_text(encoding='utf-8'))
RELEASE_PREFIX = IMAGE_METADATA['program_sha256'][:8]
OUT = ROOT / 'output/pdf'
OUT.mkdir(parents=True, exist_ok=True)
WIDTH, HEIGHT = 612, 792
LEFT, RIGHT, TOP, BOTTOM = 50, 50, 55, 48
BODY_WIDTH = WIDTH - LEFT - RIGHT
INK = colors.HexColor('#18324b')
ACCENT = colors.HexColor('#087f8c')
GRAY = colors.HexColor('#526577')
PALE = colors.HexColor('#f0f4f7')
LINE = colors.HexColor('#d4dfe6')
FONT_DIR = Path('C:/Windows/Fonts')
for name, filename in [('Body','arial.ttf'), ('BodyBold','arialbd.ttf'),
                       ('BodyItalic','ariali.ttf'), ('Code','consola.ttf'),
                       ('CodeBold','consolab.ttf')]:
    pdfmetrics.registerFont(TTFont(name, str(FONT_DIR / filename)))
pdfmetrics.registerFontFamily('Body', normal='Body', bold='BodyBold', italic='BodyItalic', boldItalic='BodyBold')
pdfmetrics.registerFontFamily('Code', normal='Code', bold='CodeBold', italic='Code', boldItalic='CodeBold')

styles = {
    'body': ParagraphStyle('Body', fontName='Body', fontSize=10, leading=14,
                           textColor=INK, spaceAfter=7, splitLongWords=True,
                           allowWidows=0, bulletFontName='Body'),
    'h1': ParagraphStyle('H1', fontName='BodyBold', fontSize=21, leading=26,
                        textColor=INK, spaceBefore=8, spaceAfter=14, keepWithNext=True),
    'h2': ParagraphStyle('H2', fontName='BodyBold', fontSize=13.2, leading=17,
                        textColor=ACCENT, spaceBefore=14, spaceAfter=7, keepWithNext=True),
    'h3': ParagraphStyle('H3', fontName='BodyBold', fontSize=10.7, leading=14,
                        textColor=INK, spaceBefore=10, spaceAfter=5, keepWithNext=True),
    'table': ParagraphStyle('TableBody', fontName='Body', fontSize=8.7, leading=11.7,
                           textColor=INK, splitLongWords=True),
    'table_head': ParagraphStyle('TableHead', fontName='BodyBold', fontSize=8.7,
                                leading=11.7, textColor=colors.white),
    'caption': ParagraphStyle('Caption', fontName='Body', fontSize=8.2, leading=11,
                             textColor=GRAY, spaceBefore=5, spaceAfter=9),
    'cover_title': ParagraphStyle('CoverTitle', fontName='BodyBold', fontSize=40,
                                 leading=47, textColor=INK, spaceAfter=2),
    'cover_sub': ParagraphStyle('CoverSub', fontName='Body', fontSize=29,
                               leading=36, textColor=ACCENT, spaceAfter=16),
    'lead': ParagraphStyle('Lead', fontName='Body', fontSize=13, leading=18,
                          textColor=INK, spaceAfter=12),
}

def clean(text):
    return text.replace('\u2014',' - ').replace('\u2013','-').replace('\u2011','-').replace('\u00a0',' ')

def inline(tokens, code_size=9):
    result=[]
    for t in tokens or []:
        if t.type == 'text': result.append(html.escape(clean(t.content)))
        elif t.type == 'code_inline':
            result.append(f'<font name="Code" size="{code_size}">{html.escape(clean(t.content))}</font>')
        elif t.type == 'strong_open': result.append('<b>')
        elif t.type == 'strong_close': result.append('</b>')
        elif t.type == 'em_open': result.append('<i>')
        elif t.type == 'em_close': result.append('</i>')
        elif t.type in ('softbreak','hardbreak'): result.append(' ' if t.type == 'softbreak' else '<br/>')
        elif t.type == 'link_open':
            url=t.attrGet('href') or ''
            result.append('<link href="'+html.escape(url, quote=True)+'" color="#087f8c">' if url.startswith(('http://','https://')) else '<font color="#087f8c">')
        elif t.type == 'link_close':
            # Markdown links in the audited chapters use no nested links.
            opening=next((r for r in reversed(result) if r.startswith(('<link ','<font color='))), '')
            result.append('</link>' if opening.startswith('<link ') else '</font>')
        elif t.type == 'html_inline': result.append(html.escape(t.content))
        elif t.type == 'image': result.append(html.escape(t.content))
    return ''.join(result)

class CodeBlock(Flowable):
    def __init__(self, code, continued=False):
        super().__init__()
        self.lines=clean(code).expandtabs(2).rstrip('\n').split('\n')
        self.font_size=8.6
        self.leading=11.5
        self.spaceBefore=3
        self.spaceAfter=10
        self.continued=continued
    def wrap(self, avail_width, avail_height):
        self.width=avail_width
        longest=max((pdfmetrics.stringWidth(s,'Code',self.font_size) for s in self.lines), default=0)
        if longest > avail_width-20:
            raise ValueError('Code line exceeds page width: '+max(self.lines,key=len))
        self.height=len(self.lines)*self.leading+18
        return self.width,self.height
    def split(self, avail_width, avail_height):
        count=int((avail_height-18)//self.leading)
        if count < 3 or len(self.lines)-count < 2: return []
        return [CodeBlock('\n'.join(self.lines[:count]), self.continued),
                CodeBlock('\n'.join(self.lines[count:]), True)]
    def draw(self):
        c=self.canv
        c.setFillColor(PALE)
        c.roundRect(0,0,self.width,self.height,4,fill=1,stroke=0)
        c.setStrokeColor(LINE)
        c.setLineWidth(.45)
        c.line(0,self.height-1,self.width,self.height-1)
        text=c.beginText(10,self.height-10-self.font_size)
        text.setFont('Code',self.font_size)
        text.setLeading(self.leading)
        text.setFillColor(INK)
        for line in self.lines: text.textLine(line)
        c.drawText(text)

class GuideDoc(BaseDocTemplate):
    def __init__(self, filename):
        super().__init__(str(filename), pagesize=(WIDTH,HEIGHT),
                         leftMargin=LEFT, rightMargin=RIGHT, topMargin=TOP,
                         bottomMargin=BOTTOM, title='MyScheme Usage Guide',
                         author='MyScheme project', subject='Native C64 Scheme, mathematics, graphics, plotting, REU, and Ultimate turbo',
                         pageCompression=1)
        frame=Frame(LEFT,BOTTOM,BODY_WIDTH,HEIGHT-TOP-BOTTOM,
                    leftPadding=0,rightPadding=0,topPadding=0,bottomPadding=0)
        self.addPageTemplates(PageTemplate(id='guide',frames=[frame],onPage=self.decorate))
    def decorate(self, c, doc):
        c.saveState()
        if doc.page > 1:
            c.setStrokeColor(LINE);c.setLineWidth(.5)
            c.line(LEFT,HEIGHT-35,WIDTH-RIGHT,HEIGHT-35)
            c.setFont('BodyBold',8);c.setFillColor(INK)
            c.drawString(LEFT,HEIGHT-25,'MYSCHEME  /  USAGE GUIDE')
            c.setFont('Body',8);c.setFillColor(GRAY)
            c.drawRightString(WIDTH-RIGHT,HEIGHT-25,'C64 + 16 MiB REU')
            c.line(LEFT,33,WIDTH-RIGHT,33)
            c.drawString(LEFT,21,'Verified release '+RELEASE_PREFIX+'  |  15 December 2026')
            c.drawRightString(WIDTH-RIGHT,21,str(doc.page))
        else:
            c.setFillColor(ACCENT);c.rect(LEFT,HEIGHT-35,54,5,fill=1,stroke=0)
        c.restoreState()
    def afterFlowable(self, flowable):
        if isinstance(flowable,Paragraph) and hasattr(flowable,'guide_level'):
            level=flowable.guide_level
            if level <= 1:
                name=flowable.guide_bookmark
                self.canv.bookmarkPage(name)
                text=flowable.getPlainText()
                self.canv.addOutlineEntry(text,name,level=level,closed=(level==0))
                self.notify('TOCEntry',(level,text,self.page,name))

def table_from_tokens(tokens, start):
    rows=[];row=[];cell=[];is_header=False;i=start+1
    while i<len(tokens):
        t=tokens[i]
        if t.type=='table_close': break
        if t.type=='tr_open': row=[]
        elif t.type in ('th_open','td_open'): cell=[];is_header=t.type=='th_open'
        elif t.type=='inline': cell.append(inline(t.children,7.9))
        elif t.type in ('th_close','td_close'):
            row.append(Paragraph(' '.join(cell), styles['table_head' if is_header else 'table']))
        elif t.type=='tr_close': rows.append(row)
        i+=1
    columns=len(rows[0])
    if any(len(r)!=columns for r in rows): raise ValueError('Uneven table')
    if columns==2: widths=[BODY_WIDTH*.39,BODY_WIDTH*.61]
    elif columns==3: widths=[BODY_WIDTH*.26,BODY_WIDTH*.34,BODY_WIDTH*.40]
    elif columns==4: widths=[BODY_WIDTH*.19,BODY_WIDTH*.20,BODY_WIDTH*.25,BODY_WIDTH*.36]
    else: widths=[BODY_WIDTH/columns]*columns
    if columns==2 and rows[0][0].getPlainText()=='Packaged report':
        widths=[BODY_WIDTH*.78,BODY_WIDTH*.22]
    table=LongTable(rows,colWidths=widths,repeatRows=1,hAlign='LEFT',spaceBefore=4,spaceAfter=12)
    table.setStyle(TableStyle([
        ('BACKGROUND',(0,0),(-1,0),INK),('VALIGN',(0,0),(-1,-1),'TOP'),
        ('ROWBACKGROUNDS',(0,1),(-1,-1),[colors.white,PALE]),
        ('LEFTPADDING',(0,0),(-1,-1),7),('RIGHTPADDING',(0,0),(-1,-1),7),
        ('TOPPADDING',(0,0),(-1,-1),6),('BOTTOMPADDING',(0,0),(-1,-1),6),
        ('LINEBELOW',(0,0),(-1,0),.6,ACCENT),
        ('LINEBELOW',(0,1),(-1,-1),.3,LINE),
    ]))
    # Keep the closing base-port reference and its final note on one page.
    if len(rows)>20 and rows[0][0].getPlainText()=='Names' and rows[1][0].getPlainText().startswith('port?'):
        table.setStyle(TableStyle([('TOPPADDING',(0,1),(-1,-1),4.1),
                                   ('BOTTOMPADDING',(0,1),(-1,-1),4.1)]))
    if len(rows)>20 and rows[0][0].getPlainText()=='Packaged report':
        table.setStyle(TableStyle([('TOPPADDING',(0,1),(-1,-1),3.5),
                                   ('BOTTOMPADDING',(0,1),(-1,-1),3.5)]))
    return table,i

def markdown_flowables(source):
    tokens=MarkdownIt('commonmark').enable('table').parse(clean(source))
    flow=[];i=0;heading_count=0;list_stack=[];first_item=False
    while i<len(tokens):
        t=tokens[i]
        if t.type=='heading_open':
            level=int(t.tag[1:]);item=tokens[i+1]
            if level==1 and flow: flow.append(PageBreak())
            if level==2 and item.content=='Sources and companion material':
                flow.append(PageBreak())
            p=Paragraph(inline(item.children, 18 if level==1 else 11),styles['h'+str(min(level,3))])
            p.guide_level=min(level-1,2);p.guide_bookmark='section-'+str(heading_count)
            heading_count+=1;flow.append(p);i+=2
        elif t.type=='paragraph_open':
            item=tokens[i+1];style=styles['body'];bullet=None
            if list_stack:
                kind,num=list_stack[-1]
                style=ParagraphStyle('List'+str(i),parent=style,leftIndent=14*len(list_stack),
                                     bulletIndent=14*(len(list_stack)-1),spaceAfter=5)
                if first_item:
                    bullet='\u2022' if kind=='bullet' else str(num)+'.'
                    if kind=='ordered': list_stack[-1][1]+=1
                    first_item=False
            p=Paragraph(inline(item.children),style,bulletText=bullet)
            if i+3<len(tokens) and tokens[i+3].type in ('table_open','fence') and len(item.content)<450:
                p.keepWithNext=True
            flow.append(p);i+=2
        elif t.type in ('fence','code_block'): flow.append(CodeBlock(t.content))
        elif t.type=='table_open':
            table,i=table_from_tokens(tokens,i);flow.append(table)
        elif t.type in ('bullet_list_open','ordered_list_open'):
            list_stack.append(['bullet' if t.type=='bullet_list_open' else 'ordered',int(t.attrGet('start') or 1)])
        elif t.type in ('bullet_list_close','ordered_list_close'): list_stack.pop()
        elif t.type=='list_item_open': first_item=True
        elif t.type=='hr': flow.append(Spacer(1,8))
        elif t.type=='html_block' and t.content.strip():
            raise ValueError('Unexpected raw HTML in guide source')
        i+=1
    return flow

def appendix(validation):
    rows='\n'.join('| `'+r['report'].replace('build/','')+'` | '+str(r['passed'])+' / '+str(r['total'])+' |'
                   for r in validation['reports'])
    return f'''# Build, verification, and further reading

## Release identity and rebuilding

This guide describes the optimized plotting release compiled with 64tass 1.60.3243.
The same myscheme.prg runs on the C64 Ultimate and VICE. The packed PRG is self-contained.
The intermediate myscheme-native.prg is not the program to launch.

| Artifact | Verified identity |
| --- | --- |
| Unified PRG | {validation['program_bytes']:,} bytes; requests Ultimate speed index 15 when exposed. |
| SHA-256 | `{validation['program_sha256']}` |

From the source folder in PowerShell, using Python 3 and the supplied
neighboring assembler and VICE folders:

```powershell
./build.ps1
python tools/make_disk.py
./run-vice.ps1
```

The build packs native code and the Scheme bootstrap with LZ/Huffman
coding. The loader stages these in private REU storage before expansion.
User calculations and drawing then execute on the C64. Host build and test
tools are development utilities, not a calculation or rendering backend.

The loader detects exposed Ultimate turbo registers before writes and
requests index 15 before native decompression and again before Scheme
initialization. Ordinary C64/VICE runs use the same executable and leave
unavailable turbo registers untouched. Ultimate software turbo control must
be enabled in the device menu. Rebuild with ./build.ps1 -UltimateTurboIndex -1
to leave startup speed unchanged on every device.

## Validation record

The {len(validation['reports'])} report sets below identify their tested programs or build-tool inputs.
Use program hashes to match runtime validation to an executable. Sharded
runs preserve the original case indices and order. Their retained prefix
provenance can contain unexecuted rows; canonical reports use only completed,
disjoint cases. This is regression evidence, not exhaustive proof or formal
R7RS certification. Physical Ultimate clock changes have not been tested.

| Packaged report | Passed / total |
| --- | --- |
{rows}

## Sources and companion material

The 702 retained Chibi groups are the original exact16/ASCII compatibility
baseline. They do not cover every newly supported float input. Focused
float, graphics, and plot suites add coverage. Read build/release-validation.json
and docs/CONFORMANCE.md for provenance and profile details. SHA256SUMS.json
records release-file checksums. The Chibi source and BSD license remain
under tests/vendor/chibi; the project license is LICENSE.

The source-verified API references in this guide were checked against
libraries.scm, float.scm/float.asm, graphics.scm/graphics.asm, plotting.scm,
time.scm/time.asm, heap.scm/heap_stats.asm,
ports.asm/data.scm, architecture.inc, and the focused tests. Companion
references are README.md, GRAPHICS.txt, docs/FLOATING-POINT.md,
docs/PLOTTING.md, docs/PLOTTING-PERFORMANCE.md, docs/TIMING.md, docs/HEAP.md,
and docs/CONFORMANCE.md. Example files are on the D64 and
in examples/. These describe the shipped implementation's behavior.

- [R7RS-small corrected report and standard libraries](https://standards.scheme.org/corrected-r7rs/)
- [Official Ultimate turbo settings and registers](https://1541u-documentation.readthedocs.io/en/latest/config/turbo_mode.html)
- [VICE settings and resources manual](https://vice-emu.sourceforge.io/vice_6.html)
- [Annotated Commodore BASIC/KERNAL listing](https://www.pagetable.com/c64ref/c64disasm/)

The external pages above were checked on 09 December 2026. Device menus and
firmware can differ; use the documentation for the installed model/firmware.
'''

def main():
    validation=json.loads((ROOT/'build/release-validation.json').read_text(encoding='utf-8'))
    if validation['program_sha256'] != IMAGE_METADATA['program_sha256']:
        raise ValueError('Release validation and image metadata identify different executables')
    preface='''# Using this guide

MyScheme runs Scheme programs, floating-point calculations, graphics, and
plots on a C64 or Ultimate with a 16 MiB REU. VICE emulates that complete
machine. No desktop gnuplot backend is used. The graphics canvas is
320 by 200 pixels with two global colors. All specifically requested plot
families are available through Scheme procedures; the gnuplot command
language, terminal/plugin system, and full feature set are not implemented.

Start with Getting started, then Writing Scheme programs. The I/O chapter
explains disk filenames and libraries. Raw REU storage is separate from
Scheme-managed objects. The complete base reference covers all 238 exports.
The later chapters provide the heap, numeric, graphics, turbo, plot, and timing references
and complete examples. Use the PDF contents, bookmarks, or text search to
find a procedure. Code blocks omit the interactive prompt: type the forms,
not a leading greater-than sign. Semicolons introduce example comments.

The numeric model combines exact signed 16-bit integers with finite
five-byte inexact reals, roughly nine decimal digits. Character values are
Latin-1, while the physical console uses PETSCII. The heap, stack, source,
and string limits described later apply even with a 16 MiB REU. Complex
plots are slow at stock speed: begin with small samples and use VICE warp
or the optional Ultimate controls where appropriate.

The guide is tied to the verified build identified in its page footers. It documents supported behavior
and practical restrictions; passing tests do not imply formal certification.
'''
    source=preface+'\n'+(ROOT/'docs/guide-core.md').read_text(encoding='utf-8')+'\n'+(ROOT/'docs/HEAP.md').read_text(encoding='utf-8')+'\n'+(ROOT/'docs/guide-extensions.md').read_text(encoding='utf-8')+'\n'+(ROOT/'docs/TIMING.md').read_text(encoding='utf-8')+'\n'+appendix(validation)
    (ROOT/'docs/MyScheme-Usage-Guide.md').write_text(source,encoding='utf-8')
    story=[Spacer(1,10),Paragraph('COMMODORE 64  /  VICE  /  ULTIMATE',styles['caption']),
           Spacer(1,10),Paragraph('MyScheme',styles['cover_title']),
           Paragraph('Usage Guide',styles['cover_sub']),
           Paragraph('Scheme programming, floating-point mathematics,<br/>graphics, plotting, and the 16 MiB REU.',styles['lead'])]
    gallery=ROOT/'build/vice-plot-gallery/gallery.png'
    if gallery.exists():
        iw,ih=ImageReader(str(gallery)).getSize()
        image=Image(str(gallery),width=430,height=430*ih/iw)
        image.hAlign='LEFT';story.append(image)
        story.append(Paragraph('Native four-panel output captured from the C64 VIC in VICE.',styles['caption']))
    story.extend([Spacer(1,8),Paragraph('Optimized plotting / unified C64 Ultimate and VICE release<br/>6510 assembly / 64tass 1.60.3243 / 16 MiB REU required',styles['body']),PageBreak(),
                  Paragraph('Contents',styles['h1'])])
    toc=TableOfContents()
    toc.levelStyles=[ParagraphStyle('TOC0',fontName='BodyBold',fontSize=10.2,leading=15,
                                    textColor=INK,spaceBefore=5,leftIndent=0,firstLineIndent=0),
                     ParagraphStyle('TOC1',fontName='Body',fontSize=9.3,leading=13,
                                    textColor=GRAY,leftIndent=14,firstLineIndent=0)]
    toc.dotsMinLevel=0
    story.extend([toc,PageBreak()])
    story.extend(markdown_flowables(source))
    path=OUT/'MyScheme-Usage-Guide.pdf'
    GuideDoc(path).multiBuild(story)
    print(json.dumps(dict(pdf=str(path),bytes=path.stat().st_size,
                          sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                          source_words=len(source.split())),indent=2))

if __name__=='__main__': main()
