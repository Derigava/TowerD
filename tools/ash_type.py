"""Yggdrasil Ash. Original chisel alphabet on an eight-unit stave.
Build with Python + fonttools and shapely. Rows are pairs of x,y coordinates.
a,b above cap line, j below baseline. A single point cuts a lozenge.
"""
from pathlib import Path
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.geometry import LineString, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

paths = {
    'A': '083068 1555',
    'B': '08004051534404 4455574808',
    'C': '5140100117184857',
    'D': '08003052563808',
    'E': '50000858 0444',
    'F': '500008 0444',
    'G': '51401001171848575434',
    'H': '0008 5058 0454',
    'I': '0020 1018 0828',
    'J': '105057481807',
    'K': '0008 501404 1458',
    'L': '000858',
    'M': '0800356068',
    'N': '08005850',
    'O': '104051574818070110',
    'P': '08004051534404',
    'Q': '104051574818070110 3659',
    'R': '08004051534404 2458',
    'S': '514010010314445557481807',
    'T': '0060 3038',
    'U': '000718485750',
    'V': '003860',
    'W': '0018446880',
    'X': '0058 0850',
    'Y': '003460 3438',
    'Z': '00500858',
    'Б': '5000084857554404',
    'Г': '080050',
    'Д': '0817205058 09086869',
    'Ж': '004488 084480 4048',
    'З': '01104051533424 345557481807',
    'И': '00085058',
    'Й': '00085058 1b2a3a4b',
    'Л': '0817205058',
    'П': '08005058',
    'У': '002554 5018',
    'Ф': '115162655616050211 3038',
    'Ц': '00085850 586869',
    'Ч': '0003145450 5458',
    'Ш': '00086860 3038',
    'Щ': '00086860 3038 687879',
    'Ъ': '0020285867655424',
    'Ы': '00083847453404 6068',
    'Ь': '00084857554404',
    'Э': '0110405157481807 2454',
    'Ю': '0008 0424 302127386877716030',
    'Я': '58501001031454 3418',
    'Ё': '50000858 0444 1b 4b',
    'a': '0312425358 551506071848',
    'b': '00084857534212',
    'c': '5342120307184857',
    'd': '50581807031242',
    'e': '055553421203071847',
    'f': '40301018 0333',
    'g': '53594j1j 5242120306174756',
    'h': '0008 0312425358',
    'i': '10 1218',
    'j': '20 22291j0j',
    'k': '0008 521505 1548',
    'l': '000718',
    'm': '0802 0312223338 3342526368',
    'n': '0802 0312425358',
    'o': '124253574818070312',
    'p': '0j024253574818',
    'q': '5j521203071848',
    'r': '0802 031232',
    's': '42120304153546471808',
    't': '101728 0333',
    'u': '020718485752 5258',
    'v': '022852',
    'w': '0218345872',
    'x': '0248 0842',
    'y': '0228 52190j',
    'z': '02420848',
    'б': '5012030718485754431304',
    'в': '08023243443505 3546473808',
    'д': '0817224248 09085859',
    'ж': '023568 083562 3238',
    'з': '031232433525 3547381807',
    'и': '02085258',
    'й': '02085258 1a20304a',
    'л': '0817225258',
    'п': '08025258',
    'т': '0262 3238',
    'у': '0228 52190j',
    'ф': '303j 124253574818070312',
    'ц': '02084842 485859',
    'ч': '0204155552 5558',
    'ш': '02086862 3238',
    'щ': '02086862 3238 687879',
    'ъ': '0222285867564525',
    'ы': '02083847463505 6268',
    'ь': '02083847463505',
    'э': '0312324347381807 2545',
    'ю': '0208 0525 325263675838272332',
    'я': '48421203041545 2508',
    'ё': '055553421203071847 10 40',
    '0': '104051574818070110 0751',
    '1': '023038 1858',
    '2': '01104051530858',
    '3': '005023435557481807',
    '4': '4048 400565',
    '5': '500003435457481807',
    '6': '5110010718485755441405',
    '7': '005018 1444',
    '8': '104051534414030110 144455574818070514',
    '9': '0748575140100103144453',
    '.': '08',
    ',': '1709',
    ':': '02 07',
    ';': '12 1709',
    '!': '0005 08',
    '?': '01103041432425 28',
    '-': '0454',
    '+': '0464 3137',
    '=': '0353 0656',
    '/': '0850',
    '(': '20020628',
    ')': '00222608',
    '[': '20000828',
    ']': '00202808',
    '<': '410447',
    '>': '014407',
    '%': '0850 0110211201 3746574837',
    '#': '2008 5038 0363 0666',
    '*': '013561 3037 053165',
    '_': '0868',
    '|': '0009',
    '~': '0513345563',
    '^': '033063',
    '@': '5747180701106071765652 53422326273746',
    '$': '5111010314445557481807 2a29',
    '&': '5847432321120317284737 0843',
    "'": '0002',
    '"': '0002 2022',
    '`': '0022',
    '{': '30010314050738',
    '}': '00313324353708',
    '«': '210427 513457',
    '»': '012407 315437',
    '…': '08 38 68',
    '·': '04',
    '—': '0484',
    '–': '0464',
    '×': '0157 0751',
    '÷': '0464 31 37',
    '±': '0464 3036 0868',
    '∞': '041222667684826252160604',
    '≈': '0412335462 0715365765',
    '≥': '015406 0858',
    '→': '0464 316437',
    '←': '6404 310437',
    '↔': '0484 310437 518457',
    '↑': '3830 033063',
    '↓': '3038 053865',
    '✓': '042761',
    '₽': '08004051534404 0636',
    '€': '5140100117184857 0343 0545',
    '№': '08005850 718091928373626171 6595',
    '⠿': '02 32 05 35 08 38',
    '§': '4100012334453718 033245473807',
    'а': '0312425358 551506071848',
    '\\': '0058',
    'А': '083068 1555',
    'В': '08004051534404 4455574808',
    'Е': '50000858 0444',
    'К': '0008 501404 1458',
    'М': '0800356068',
    'Н': '0008 5058 0454',
    'О': '104051574818070110',
    'Р': '08004051534404',
    'С': '5140100117184857',
    'Т': '0060 3038',
    'Х': '0058 0850',
    'е': '055553421203071847',
    'к': '0008 521505 1548',
    'н': '0208 5258 0555',
    'о': '124253574818070312',
    'р': '0j02425357481807',
    'с': '5342120307184857',
    'х': '0248 0842',
    'г': '080242',
    'м': '0802356268',
    'Δ': '08306808',
    '✕': '0157 0751',
    '−': '0454',
    '─': '0484',
    ' ': '',
    '\xa0': '',
    '🙂': '206082866828060220 33 53 25365665',
    '😄': '206082866828060220 33 53 256556473625',
    '😟': '206082866828060220 33 53 27365667',
    '😐': '206082866828060220 33 53 2666',
}

def build(style):
    glyphs, metrics, cmap = {}, {}, {}
    for char,strokes in {None:'0040480800 0048',**paths}.items():
        name = '.notdef' if not char else 'u%05X'%ord(char)
        if char: cmap[ord(char)] = name
        pen, shapes = TTGlyphPen(None), []
        def point(c):
            return {'a':-1,'b':-2,'j':10}.get(c,int(c) if c.isdigit() else 0)
        for stripe in strokes.split():
            assert len(stripe)%2==0, (char,stripe)
            pts = [(point(x)*86,(8-point(y))*90) for x,y in zip(stripe[::2],stripe[1::2])]
            if len(pts)==1:
                x,y=pts[0]
                shapes.append(Polygon([(x-61,y),(x,y+70),(x+61,y),(x,y-70)]))
                continue
            width=37 if char and char in '🙂😄😟😐№' else (43 if not style else 46)
            shapes.append(LineString(pts).buffer(width,cap_style='square',join_style='mitre',mitre_limit=1.42))
            # Wedge terminals cut like a split ash leaf.
            if style == "" and char and char.isalpha():
                for (x,y),(x2,y2) in [(pts[0],pts[1]),(pts[-1],pts[-2])]:
                    if x==x2 and y in (0,720) and abs(y-y2)>300:
                        sign=1 if y==0 else -1
                        shapes.append(Polygon([(x-72,y-40*sign),(x+72,y-40*sign),(x,y+124*sign)]))
        advance=300
        if shapes:
            union=unary_union(shapes)
            left,_,right,_=union.bounds
            pad=55 if not style else 58
            advance=round(right-left)+pad*2
            if char and char.isdigit():
                pad+=(630-advance)//2
                advance=630
            for shape in getattr(union,'geoms',[union]):
                poly=orient(shape,sign=-1)
                for ring in [poly.exterior,*poly.interiors]:
                    coords=[(round(x-left+pad),round(y)) for x,y in ring.coords[:-1]]
                    pen.moveTo(coords[0])
                    for pt in coords[1:]: pen.lineTo(pt)
                    pen.closePath()
        if style == "Mono":
            if shapes:
                scale = min(1, 516/(right-left))
                pad = round(300-(right-left)*scale/2)
                pen.points = [(round(300+(x-advance/2)*scale),y) for x,y in pen.points]
            advance = 600
        glyphs[name]=pen.glyph()
        metrics[name]=(advance,pad if shapes else 0)
    font=FontBuilder(1000,isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(cmap)
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics(metrics)
    font.setupHorizontalHeader(ascent=955,descent=-245)
    font.setupNameTable(dict(familyName='Yggdrasil Ash '+style,styleName='Regular',fullName='Yggdrasil Ash '+style+' Regular',psName='YggdrasilAsh'+style+'-Regular'))
    font.setupOS2(sTypoAscender=955,sTypoDescender=-245,usWinAscent=975,usWinDescent=245)
    font.setupPost()
    font.save(Path(__file__).resolve().parents[1]/f'yggdrasil/assets/fonts/YggdrasilAsh{style}.ttf')
if __name__=='__main__':
    for variant in ('','Text','Mono'): build(variant)
