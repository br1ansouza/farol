"""Descreve uma cena em camadas e emite o AnimatedVectorDrawable e quadros em SVG para conferência."""
import hashlib
import math

CORES = {
    "escuro": dict(fundo="#18191b", longe="#25272a", meio="#3b3f45", chao="#5d636b", corpo2="#7d828b",
                   corpo="#b0b4ba", tinta="#edeef0", luz="#edeef0"),
    "claro": dict(fundo="#ffffff", longe="#eceef0", meio="#d3d6da", chao="#aeb2b8", corpo2="#878c95",
                  corpo="#5a6068", tinta="#1c2024", luz="#ffffff"),
}

LINEAR = "linear"; SUAVE = "suave"; SAIDA = "saida"; ENTRADA = "entrada"
INTERP = {LINEAR: "@android:anim/linear_interpolator", SUAVE: "@android:anim/accelerate_decelerate_interpolator",
          SAIDA: "@android:anim/decelerate_interpolator", ENTRADA: "@android:anim/accelerate_interpolator"}

def curva(tipo, f):
    if tipo == SUAVE: return (math.cos((f + 1) * math.pi) / 2) + 0.5
    if tipo == SAIDA: return 1 - (1 - f) ** 2
    if tipo == ENTRADA: return f * f
    return f

class Anim:
    def __init__(s, prop, de=None, ate=None, ms=1000, curva=LINEAR, vaivem=False, atraso=0, quadros=None, vezes=None):
        s.prop, s.de, s.ate, s.ms, s.curva, s.vaivem, s.atraso, s.quadros, s.vezes = prop, de, ate, ms, curva, vaivem, atraso, quadros, vezes
    def valor(s, t):
        t -= s.atraso
        if t < 0: return s.quadros[0][1] if s.quadros else s.de
        n = int(t // s.ms); f = (t % s.ms) / s.ms
        if s.vezes is not None and n > s.vezes: n, f = s.vezes, 1.0
        if s.vaivem and n % 2 == 1: f = 1 - f
        if s.quadros:
            for (f0, v0), (f1, v1) in zip(s.quadros, s.quadros[1:]):
                if f <= f1: return v0 + (v1 - v0) * ((f - f0) / (f1 - f0) if f1 > f0 else 0)
            return s.quadros[-1][1]
        return s.de + (s.ate - s.de) * curva(s.curva, f)
    def xml(s, ind):
        rep = "infinite" if s.vezes is None else str(s.vezes)
        base = f'{ind}<objectAnimator\n{ind}    android:duration="{s.ms}"\n{ind}    android:interpolator="{INTERP[s.curva]}"\n{ind}    android:repeatCount="{rep}"'
        if s.vaivem: base += f'\n{ind}    android:repeatMode="reverse"'
        if s.atraso: base += f'\n{ind}    android:startOffset="{s.atraso}"'
        if s.quadros:
            q = "".join(f'\n{ind}        <keyframe android:fraction="{f:g}" android:value="{v:g}" />' for f, v in s.quadros)
            return base + f'>\n{ind}    <propertyValuesHolder android:propertyName="{s.prop}" android:valueType="floatType">{q}\n{ind}    </propertyValuesHolder>\n{ind}</objectAnimator>'
        return base + f'\n{ind}    android:propertyName="{s.prop}"\n{ind}    android:valueFrom="{s.de:g}"\n{ind}    android:valueTo="{s.ate:g}"\n{ind}    android:valueType="floatType" />'

class Forma:
    def __init__(s, d, cor, alfa=1.0, nome=None, anims=()):
        s.d, s.cor, s.alfa, s.nome, s.anims = d, cor, alfa, nome, list(anims)

class Degrade:
    """Retângulo que vai da cor do fundo (em x0) ao transparente (em x1)."""
    def __init__(s, x0, x1, y, h): s.x0, s.x1, s.y, s.h = x0, x1, y, h

class Grupo:
    def __init__(s, *filhos, nome=None, x=0, y=0, giro=0, px=0, py=0, escala=1, anims=()):
        s.filhos, s.nome, s.x, s.y, s.giro, s.px, s.py, s.escala, s.anims = list(filhos), nome, x, y, giro, px, py, escala, list(anims)

def f(v): return f"{v:.2f}".rstrip("0").rstrip(".")
def circulo(cx, cy, r): return f"M{f(cx-r)},{f(cy)}a{f(r)},{f(r)} 0 1,0 {f(2*r)},0a{f(r)},{f(r)} 0 1,0 {f(-2*r)},0Z"
def elipse(cx, cy, rx, ry): return f"M{f(cx-rx)},{f(cy)}a{f(rx)},{f(ry)} 0 1,0 {f(2*rx)},0a{f(rx)},{f(ry)} 0 1,0 {f(-2*rx)},0Z"
def ret(x, y, w, h, r=0):
    if r == 0: return f"M{f(x)},{f(y)}h{f(w)}v{f(h)}h{f(-w)}Z"
    return (f"M{f(x+r)},{f(y)}h{f(w-2*r)}a{f(r)},{f(r)} 0 0,1 {f(r)},{f(r)}v{f(h-2*r)}a{f(r)},{f(r)} 0 0,1 {f(-r)},{f(r)}"
            f"h{f(-(w-2*r))}a{f(r)},{f(r)} 0 0,1 {f(-r)},{f(-r)}v{f(-(h-2*r))}a{f(r)},{f(r)} 0 0,1 {f(r)},{f(-r)}Z")

class Cena:
    def __init__(s, nome, largura, altura, raiz): s.nome, s.l, s.a, s.raiz = nome, largura, altura, raiz

    def limitar(s, total_ms):
        """Cada animação repete só até completar mais ou menos total_ms, terminando na pose em que começou."""
        def no(g):
            if isinstance(g, Degrade): return
            for an in g.anims:
                if an.vaivem:
                    # Ida e volta inteiras, para parar onde começou; o que é lento demais anda mais depressa.
                    if 2 * an.ms > total_ms: an.ms = total_ms // 2
                    n = max(2, round(total_ms / an.ms)); n += n % 2
                elif an.ms > total_ms and not an.quadros:
                    # Fundo que rola devagar: anda só o trecho que cabe no tempo e para ali.
                    an.ate = an.de + (an.ate - an.de) * total_ms / an.ms; an.ms = total_ms; n = 1
                else:
                    n = max(1, round((total_ms - an.atraso) / an.ms))
                an.vezes = n - 1
            for x in getattr(g, "filhos", []): no(x)
        no(s.raiz); return s

    # --- SVG de conferência, no instante t (ms) ---
    def svg(s, tema, t, zoom=4):
        c = CORES[tema]; n = [0]
        def no(g):
            if isinstance(g, Degrade):
                n[0] += 1; a, b = min(g.x0, g.x1), max(g.x0, g.x1)
                return (f'<defs><linearGradient id="d{n[0]}" gradientUnits="userSpaceOnUse" x1="{g.x0}" x2="{g.x1}" y1="0" y2="0"><stop offset="0" stop-color="{c["fundo"]}"/>'
                        f'<stop offset="1" stop-color="{c["fundo"]}" stop-opacity="0"/></linearGradient></defs><rect x="{a}" y="{g.y}" width="{b-a}" height="{g.h}" fill="url(#d{n[0]})"/>')
            if isinstance(g, Forma):
                alfa = g.alfa
                for a in g.anims:
                    if a.prop == "fillAlpha": alfa = a.valor(t)
                return f'<path d="{g.d}" fill="{c[g.cor]}" fill-opacity="{alfa:.3f}"/>'
            v = dict(translateX=g.x, translateY=g.y, rotation=g.giro, scaleX=g.escala, scaleY=g.escala)
            for a in g.anims: v[a.prop] = a.valor(t)
            # Mesma ordem do VectorDrawable: escala e giro em torno do pivô, depois o deslocamento.
            tr = (f'translate({v["translateX"]:.3f},{v["translateY"]:.3f}) translate({g.px},{g.py}) rotate({v["rotation"]:.3f}) '
                  f'scale({v["scaleX"]:.3f},{v["scaleY"]:.3f}) translate({-g.px},{-g.py})')
            return f'<g transform="{tr}">' + "".join(no(x) for x in g.filhos) + "</g>"
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{s.l*zoom}" height="{s.a*zoom}" viewBox="0 0 {s.l} {s.a}">'
                f'<rect width="{s.l}" height="{s.a}" fill="{c["fundo"]}"/>' + no(s.raiz) + "</svg>")

    # --- AnimatedVectorDrawable ---
    def avd(s, comentario):
        alvos = []; cont = [0]; s.animadores = {}
        def nome(g, prefixo):
            if not g.nome:
                cont[0] += 1; g.nome = f"{prefixo}{cont[0]}"
            return g.nome
        def no(g, ind):
            if isinstance(g, Degrade):
                a, b = min(g.x0, g.x1), max(g.x0, g.x1)
                return (f'{ind}<path android:pathData="M{a},{g.y}h{b-a}v{g.h}h{a-b}Z">\n{ind}    <aapt:attr name="android:fillColor">\n'
                        f'{ind}        <gradient\n{ind}            android:endColor="@color/widget_fundo_transparente"\n{ind}            android:endX="{g.x1}"\n'
                        f'{ind}            android:startColor="@color/widget_fundo"\n{ind}            android:startX="{g.x0}"\n{ind}            android:type="linear" />\n'
                        f'{ind}    </aapt:attr>\n{ind}</path>\n')
            if isinstance(g, Forma):
                at = ""
                if g.anims: at += f'\n{ind}    android:name="{nome(g, "forma")}"'; alvos.append(g)
                at += f'\n{ind}    android:fillColor="@color/cena_{g.cor}"' if g.cor != "fundo" else f'\n{ind}    android:fillColor="@color/widget_fundo"'
                if g.alfa != 1.0 or g.anims: at += f'\n{ind}    android:fillAlpha="{g.alfa:g}"'
                return f'{ind}<path{at}\n{ind}    android:pathData="{g.d}" />\n'
            at = ""
            if g.anims: at += f'\n{ind}    android:name="{nome(g, "grupo")}"'; alvos.append(g)
            for k, v, padrao in (("translateX", g.x, 0), ("translateY", g.y, 0), ("rotation", g.giro, 0), ("pivotX", g.px, 0),
                                 ("pivotY", g.py, 0), ("scaleX", g.escala, 1), ("scaleY", g.escala, 1)):
                if v != padrao: at += f'\n{ind}    android:{k}="{v:g}"'
            return f'{ind}<group{at}>\n' + "".join(no(x, ind + "    ") for x in g.filhos) + f'{ind}</group>\n'
        corpo = no(s.raiz, "            ")
        # Cada animação vira um arquivo em res/animator, com nome tirado do conteúdo: a mesma animação
        # (o giro da roda, o passo de uma perna) serve a todas as variantes da cena sem se repetir no APK.
        alvo_xml = ""
        for g in alvos:
            if len(g.anims) == 1: dentro = g.anims[0].xml("")
            else: dentro = "<set>\n" + "\n".join(a.xml("    ") for a in g.anims) + "\n</set>"
            dentro = dentro.replace("<objectAnimator", '<objectAnimator xmlns:android="http://schemas.android.com/apk/res/android"', 1) if len(g.anims) == 1 \
                else dentro.replace("<set>", '<set xmlns:android="http://schemas.android.com/apk/res/android">', 1)
            nome_do_arquivo = "cena_" + hashlib.sha1(dentro.encode()).hexdigest()[:10]
            s.animadores[nome_do_arquivo] = '<?xml version="1.0" encoding="utf-8"?>\n' + dentro + "\n"
            alvo_xml += f'\n    <target\n        android:name="{g.nome}"\n        android:animation="@animator/{nome_do_arquivo}" />\n'
        return (f'<?xml version="1.0" encoding="utf-8"?>\n<!-- {comentario} -->\n'
                f'<animated-vector xmlns:android="http://schemas.android.com/apk/res/android"\n    xmlns:aapt="http://schemas.android.com/aapt">\n'
                f'    <aapt:attr name="android:drawable">\n        <vector\n            android:width="{s.l}dp"\n            android:height="{s.a}dp"\n'
                f'            android:viewportWidth="{s.l}"\n            android:viewportHeight="{s.a}">\n{corpo}        </vector>\n    </aapt:attr>\n{alvo_xml}</animated-vector>\n')
