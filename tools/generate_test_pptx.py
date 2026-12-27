#!/usr/bin/env python3
"""Generate a 10-slide standard PPTX test deck for PPTNDI-Mac.

Uses only plain OOXML shapes (rectangles) and text so that both PowerPoint /
Keynote and the lightweight SlideRenderer in this prototype can open it reliably.
"""
import html
import os
import re
import sys
import zipfile

W, H = 12192000, 6858000  # 16:9, 13.333 x 7.5 in
EMU = 914400
NS_P = "http://schemas.openxmlformats.org/presentationml/2006/main"
NS_A = "http://schemas.openxmlformats.org/drawingml/2006/main"
NS_R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"


def rect(x, y, w, h, fill, text="", sz=2400, bold=False, align="l", shape_id=2):
    """Return a <p:sp> rectangle with optional solid fill and text."""
    x, y, w, h = int(x), int(y), int(w), int(h)
    fill_xml = f'<a:solidFill><a:srgbClr val="{fill}"/></a:solidFill>' if fill else "<a:noFill/>"
    b = ' b="1"' if bold else ""
    text_xml = ""
    if text:
        lines = text.split("\n")
        paras = []
        for line in lines:
            esc = html.escape(line)
            paras.append(
                f'<a:p><a:pPr algn="{align}"/>'
                f'<a:r><a:rPr lang="zh-CN" sz="{sz}"{b} dirty="0"/>'
                f"<a:t>{esc}</a:t></a:r></a:p>"
            )
        text_xml = (
            '<p:txBody><a:bodyPr wrap="square" lIns="91440" tIns="45720" '
            'rIns="91440" bIns="45720" anchor="ctr"/>'
            "<a:lstStyle/>" + "".join(paras) + "</p:txBody>"
        )
    return (
        "<p:sp>"
        f'<p:nvSpPr><p:cNvPr id="{shape_id}" name="Shape {shape_id}"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        f'<p:spPr><a:xfrm><a:off x="{x}" y="{y}"/><a:ext cx="{w}" cy="{h}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        f"{fill_xml}</p:spPr>"
        f"{text_xml}"
        "</p:sp>"
    )


def slide_xml(shapes):
    cnt = [2]

    def renumber(m):
        sid = cnt[0]
        cnt[0] += 1
        return f'<p:cNvPr id="{sid}" name="Shape {sid}"/>'

    body = [re.sub(r'<p:cNvPr id="\d+" name="Shape \d+"/>', renumber, sh) for sh in shapes]
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        f'<p:sld xmlns:a="{NS_A}" xmlns:r="{NS_R}" xmlns:p="{NS_P}">'
        "<p:cSld><p:spTree>"
        "<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>"
        "<p:grpSpPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/>"
        "<a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr>"
        + "".join(body)
        + "</p:spTree></p:cSld>"
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
        "</p:sld>"
    )


def make_slides():
    slides = []

    def base(page, bg, accent, title, subtitle):
        """Common chrome: full-bleed background, accent bar, page number, title."""
        s = [
            rect(0, 0, W, H, bg),
            rect(0, 0, W, 0.28 * EMU, accent),
            rect(0.6 * EMU, 0.55 * EMU, 2.2 * EMU, 0.9 * EMU, accent,
                 f"{page:02d} / 10", sz=4000, bold=True, align="ctr"),
            rect(0.6 * EMU, 1.65 * EMU, 12.1 * EMU, 0.85 * EMU, "",
                 title, sz=4000, bold=True),
            rect(0.6 * EMU, 2.55 * EMU, 12.1 * EMU, 0.55 * EMU, "",
                 subtitle, sz=1900),
            rect(0.6 * EMU, 6.95 * EMU, 12.1 * EMU, 0.35 * EMU, "",
                 "PPT-NDI Mac  ·  10 页测试文稿  ·  16:9 / 1280x720 RGBA", sz=1200),
        ]
        return s

    # 1. Cover
    s = [
        rect(0, 0, W, H, "F2F6FC"),
        rect(0, 0, 0.45 * EMU, H, "2B6EE6"),
        rect(0.95 * EMU, 1.0 * EMU, 2.6 * EMU, 0.8 * EMU, "2B6EE6",
             "PAGE 01", sz=3200, bold=True, align="ctr"),
        rect(0.95 * EMU, 2.15 * EMU, 11.4 * EMU, 1.2 * EMU, "",
             "PPT-NDI Mac  测试演示文稿", sz=5400, bold=True),
        rect(0.95 * EMU, 3.45 * EMU, 11.4 * EMU, 0.7 * EMU, "",
             "用于验证 PPTX 解析 · 逐页翻页 · 透明通道 RGBA · NDI 自动发现", sz=2400),
        rect(0.95 * EMU, 4.5 * EMU, 3.6 * EMU, 1.0 * EMU, "2B6EE6",
             "16:9  ·  10 Slides", sz=2600, bold=True, align="ctr"),
        rect(4.8 * EMU, 4.5 * EMU, 3.6 * EMU, 1.0 * EMU, "12B886",
             "RGBA + Alpha", sz=2600, bold=True, align="ctr"),
        rect(8.65 * EMU, 4.5 * EMU, 3.6 * EMU, 1.0 * EMU, "E8590C",
             "30 fps Sender", sz=2600, bold=True, align="ctr"),
        rect(0.95 * EMU, 6.8 * EMU, 11.4 * EMU, 0.4 * EMU, "",
             "在 OBS (DistroAV) / vMix 的 NDI 源列表中选择 NDI 源即可看到本页", sz=1400),
    ]
    slides.append(s)

    # 2. Page navigation / big number
    s = base(2, "FFF9F0", "E8590C", "翻页与序号识别测试", "每页左上角序号与强调色不同，便于在视频软件中确认当前页")
    s += [
        rect(0.8 * EMU, 3.4 * EMU, 4.2 * EMU, 2.8 * EMU, "E8590C",
             "02", sz=18000, bold=True, align="ctr"),
        rect(5.4 * EMU, 3.4 * EMU, 7.0 * EMU, 0.85 * EMU, "FFE8CC",
             "用键盘左右方向键 / 上一页 · 下一页按钮切换", sz=2000),
        rect(5.4 * EMU, 4.5 * EMU, 7.0 * EMU, 0.85 * EMU, "FFE8CC",
             "静态页按 30fps 保活发送，切页才重新渲染", sz=2000),
        rect(5.4 * EMU, 5.6 * EMU, 7.0 * EMU, 0.6 * EMU, "F2F6FC",
             "透明背景模式下，未绘制区域 Alpha = 0", sz=1800),
    ]
    slides.append(s)

    # 3. Color swatches
    s = base(3, "F4F9F4", "12B886", "色彩与色块渲染测试", "验证纯色填充矩形、坐标缩放与颜色保真度")
    colors = ["2B6EE6", "12B886", "E8590C", "D6336C", "7048E8", "F59F00"]
    for i, c in enumerate(colors):
        s.append(rect((0.6 + i * 2.05) * EMU, 3.5 * EMU, 1.85 * EMU, 2.4 * EMU, c,
                      c, sz=1800, bold=True, align="ctr"))
    s.append(rect(0.6 * EMU, 6.15 * EMU, 12.1 * EMU, 0.5 * EMU, "E3FCEF",
                  "色值：#2B6EE6  #12B886  #E8590C  #D6336C  #7048E8  #F59F00", sz=1600))
    slides.append(s)

    # 4. Safe area / layout grid
    s = base(4, "F5F3FF", "7048E8", "版心与安全区测试", "验证 16:9 画布边缘、四角与居中对齐")
    s += [
        rect(0.6 * EMU, 3.3 * EMU, 12.1 * EMU, 3.2 * EMU, "E5DBFF"),
        rect(0.6 * EMU, 3.3 * EMU, 0.35 * EMU, 3.2 * EMU, "7048E8"),
        rect(12.35 * EMU, 3.3 * EMU, 0.35 * EMU, 3.2 * EMU, "7048E8"),
        rect(0.6 * EMU, 3.3 * EMU, 12.1 * EMU, 0.3 * EMU, "7048E8"),
        rect(0.6 * EMU, 6.2 * EMU, 12.1 * EMU, 0.3 * EMU, "7048E8"),
        rect(3.0 * EMU, 4.4 * EMU, 7.3 * EMU, 1.0 * EMU, "FFFFFF",
             "SAFE AREA  ·  安全区内", sz=2600, bold=True, align="ctr"),
    ]
    slides.append(s)

    # 5. Font size ladder
    s = base(5, "FFF5F5", "D6336C", "字号与文字排版测试", "验证不同 sz 属性与文本在矩形内的绘制")
    rows = [(4800, "大号标题 48pt"), (3600, "中号副标题 36pt"), (2600, "正文内容 26pt"),
            (1800, "注释说明 18pt · PPTX → RGBA → NDI Sender")]
    for i, (sz, txt) in enumerate(rows):
        s.append(rect(0.8 * EMU, (3.25 + i * 0.88) * EMU, 11.7 * EMU, 0.78 * EMU,
                      "FFE3E3" if i % 2 == 0 else "FFF0F0", txt, sz=sz, bold=(i == 0)))
    slides.append(s)

    # 6. Two-column layout
    s = base(6, "F2F6FC", "2B6EE6", "左右分栏布局测试", "常见汇报版式：左侧文字要点，右侧视觉区块")
    s += [
        rect(0.6 * EMU, 3.35 * EMU, 5.8 * EMU, 3.2 * EMU, "FFFFFF"),
        rect(0.95 * EMU, 3.7 * EMU, 5.1 * EMU, 0.6 * EMU, "", "•  NDI Sender 每帧 RGBA", sz=2200),
        rect(0.95 * EMU, 4.45 * EMU, 5.1 * EMU, 0.6 * EMU, "", "•  30fps 定时推送", sz=2200),
        rect(0.95 * EMU, 5.2 * EMU, 5.1 * EMU, 0.6 * EMU, "", "•  静态页保活 / 切页重绘", sz=2200),
        rect(0.95 * EMU, 5.95 * EMU, 5.1 * EMU, 0.6 * EMU, "", "•  mDNS 自动发现", sz=2200),
        rect(6.8 * EMU, 3.35 * EMU, 5.9 * EMU, 3.2 * EMU, "2B6EE6",
             "NDI", sz=9000, bold=True, align="ctr"),
    ]
    slides.append(s)

    # 7. 3x3 grid
    s = base(7, "F8F9FA", "0CA678", "矩阵网格与多色块测试", "3 × 3 网格用于检测坐标映射与缩放精度")
    palette = ["1098AD", "0CA678", "37B24D", "FAB005", "FD7E14", "F03E3E",
               "7048E8", "D6336C", "1C7ED6"]
    for r in range(3):
        for c in range(3):
            idx = r * 3 + c
            s.append(rect((1.3 + c * 3.7) * EMU, (3.25 + r * 1.15) * EMU,
                          3.3 * EMU, 0.95 * EMU, palette[idx],
                          f"R{r + 1}C{c + 1}", sz=2200, bold=True, align="ctr"))
    slides.append(s)

    # 8. Lower third (transparent overlay test)
    s = base(8, "EFF6FF", "1C7ED6", "下三分之一条 · 透明叠加测试", "透明背景下仅色条可见，适合叠加在直播画面上")
    s += [
        rect(0.8 * EMU, 5.55 * EMU, 0.18 * EMU, 1.1 * EMU, "E8590C"),
        rect(0.98 * EMU, 5.55 * EMU, 7.6 * EMU, 0.62 * EMU, "1C7ED6",
             "主讲人姓名  ·  职务 / 头衔", sz=2600, bold=True),
        rect(0.98 * EMU, 6.17 * EMU, 7.6 * EMU, 0.48 * EMU, "2B6EE6",
             "PPT-NDI Mac  Lower Third Overlay Test", sz=1600),
        rect(8.9 * EMU, 5.55 * EMU, 3.6 * EMU, 1.1 * EMU, "FFE8CC",
             "Alpha = 0 区域\n透出底层视频", sz=1800),
    ]
    slides.append(s)

    # 9. Mixed text / long text wrapping
    s = base(9, "FFFBE6", "F59F00", "中英混排与长文本测试", "Mixed CJK / Latin text & word wrapping check")
    s += [
        rect(0.8 * EMU, 3.35 * EMU, 11.7 * EMU, 1.3 * EMU, "FFF3BF",
             "NDI (Network Device Interface) 是一种基于 IP 的实时视频传输协议，"
             "支持在局域网内以低延迟发送带 Alpha 通道的视频帧。", sz=2000),
        rect(0.8 * EMU, 4.9 * EMU, 11.7 * EMU, 1.3 * EMU, "FFFFFF",
             "The NDI Sender publishes this slide as 1280x720 RGBA frames at 30 fps; "
             "OBS / vMix discovers it automatically via mDNS.", sz=1800),
        rect(0.8 * EMU, 6.4 * EMU, 11.7 * EMU, 0.45 * EMU, "F59F00",
             "数字测试：0123456789  ·  符号：/ : . - ( ) # & %", sz=1600, bold=True),
    ]
    slides.append(s)

    # 10. End page
    s = [
        rect(0, 0, W, H, "EBFBEE"),
        rect(0, 0, W, 0.28 * EMU, "12B886"),
        rect(0.6 * EMU, 0.55 * EMU, 2.2 * EMU, 0.9 * EMU, "12B886",
             "10 / 10", sz=3600, bold=True, align="ctr"),
        rect(0.6 * EMU, 2.2 * EMU, 12.1 * EMU, 1.2 * EMU, "",
             "测试结束 · END OF DECK", sz=5200, bold=True, align="ctr"),
        rect(1.8 * EMU, 3.75 * EMU, 9.7 * EMU, 0.75 * EMU, "D3F9D8",
             "若 10 页均能在 NDI 接收端正确显示，说明解析与发送链路正常", sz=2200, align="ctr"),
        rect(4.6 * EMU, 4.9 * EMU, 4.1 * EMU, 1.0 * EMU, "12B886",
             "✓  PASS", sz=3400, bold=True, align="ctr"),
        rect(0.6 * EMU, 6.95 * EMU, 12.1 * EMU, 0.35 * EMU, "",
             "PPT-NDI Mac  ·  Test Deck  ·  Generated for NDI rendering verification", sz=1200),
    ]
    slides.append(s)
    return slides


def build(out_path):
    slides = make_slides()
    n = len(slides)
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as z:
        ct = ['<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
              '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
              '<Default Extension="xml" ContentType="application/xml"/>',
              '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>',
              '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>',
              '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>',
              '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>',
              '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>',
              '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>']
        for i in range(1, n + 1):
            ct.append(f'<Override PartName="/ppt/slides/slide{i}.xml" '
                      'ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>')
        ct.append("</Types>")
        z.writestr("[Content_Types].xml", "".join(ct))

        z.writestr("_rels/.rels",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>'
                   '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
                   '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
                   "</Relationships>")

        z.writestr("docProps/core.xml",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
                   'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
                   'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
                   "<dc:title>PPT-NDI Mac 10-Slide Test Deck</dc:title>"
                   "<dc:creator>PPTNDI-Mac</dc:creator></cp:coreProperties>")
        z.writestr("docProps/app.xml",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
                   f"<Slides>{n}</Slides></Properties>")

        pres_rels = ['<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
                     '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">']
        for i in range(1, n + 1):
            pres_rels.append(
                f'<Relationship Id="rId{i}" '
                'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" '
                f'Target="slides/slide{i}.xml"/>')
        pres_rels.append(
            f'<Relationship Id="rId{n + 1}" '
            'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" '
            'Target="slideMasters/slideMaster1.xml"/>')
        pres_rels.append(
            f'<Relationship Id="rId{n + 2}" '
            'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" '
            'Target="theme/theme1.xml"/>')
        pres_rels.append("</Relationships>")
        z.writestr("ppt/_rels/presentation.xml.rels", "".join(pres_rels))

        sld_ids = "".join(f'<p:sldId id="{255 + i}" r:id="rId{i}"/>' for i in range(1, n + 1))
        z.writestr("ppt/presentation.xml",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   f'<p:presentation xmlns:a="{NS_A}" xmlns:r="{NS_R}" xmlns:p="{NS_P}">'
                   f'<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId{n + 1}"/></p:sldMasterIdLst>'
                   f"<p:sldIdLst>{sld_ids}</p:sldIdLst>"
                   f'<p:sldSz cx="{W}" cy="{H}"/><p:notesSz cx="{H}" cy="{W}"/>'
                   "</p:presentation>")

        z.writestr("ppt/slideMasters/slideMaster1.xml",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   f'<p:sldMaster xmlns:a="{NS_A}" xmlns:r="{NS_R}" xmlns:p="{NS_P}">'
                   "<p:cSld><p:spTree>"
                   '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
                   '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
                   '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
                   "</p:spTree></p:cSld>"
                   '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" '
                   'accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" '
                   'accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
                   '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
                   "</p:sldMaster>")
        z.writestr("ppt/slideMasters/_rels/slideMaster1.xml.rels",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
                   '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>'
                   "</Relationships>")
        z.writestr("ppt/slideLayouts/slideLayout1.xml",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   f'<p:sldLayout xmlns:a="{NS_A}" xmlns:r="{NS_R}" xmlns:p="{NS_P}" type="blank" preserve="1">'
                   "<p:cSld name=\"Blank\"><p:spTree>"
                   '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
                   '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
                   '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
                   "</p:spTree></p:cSld>"
                   '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>')
        z.writestr("ppt/slideLayouts/_rels/slideLayout1.xml.rels",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>'
                   "</Relationships>")
        z.writestr("ppt/theme/theme1.xml",
                   '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                   f'<a:theme xmlns:a="{NS_A}" name="PPTNDI">'
                   "<a:themeElements>"
                   '<a:clrScheme name="PPTNDI">'
                   '<a:dk1><a:srgbClr val="111111"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
                   '<a:dk2><a:srgbClr val="333333"/></a:dk2><a:lt2><a:srgbClr val="F2F2F2"/></a:lt2>'
                   '<a:accent1><a:srgbClr val="2B6EE6"/></a:accent1><a:accent2><a:srgbClr val="12B886"/></a:accent2>'
                   '<a:accent3><a:srgbClr val="E8590C"/></a:accent3><a:accent4><a:srgbClr val="D6336C"/></a:accent4>'
                   '<a:accent5><a:srgbClr val="7048E8"/></a:accent5><a:accent6><a:srgbClr val="F59F00"/></a:accent6>'
                   '<a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink>'
                   "</a:clrScheme>"
                   '<a:fontScheme name="PPTNDI"><a:majorFont><a:latin typeface="Arial"/>'
                   '<a:ea typeface="PingFang SC"/></a:majorFont><a:minorFont><a:latin typeface="Arial"/>'
                   '<a:ea typeface="PingFang SC"/></a:minorFont></a:fontScheme>'
                   '<a:fmtScheme name="PPTNDI"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
                   '</a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
                   '</a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle>'
                   '</a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
                   "</a:bgFillStyleLst></a:fmtScheme>"
                   "</a:themeElements></a:theme>")

        for i, shapes in enumerate(slides, 1):
            z.writestr(f"ppt/slides/slide{i}.xml", slide_xml(shapes))
            z.writestr(f"ppt/slides/_rels/slide{i}.xml.rels",
                       '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                       '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                       '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
                       "</Relationships>")
    print(f"Wrote {out_path} ({n} slides, {os.path.getsize(out_path)} bytes)")


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/Downloads/PPTNDI_Test_10Slides.pptx")
    build(target)
