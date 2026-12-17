"""As cenas do widget de pessoa: em casa, em um lugar do grupo, a pé, em veículo e a paisagem parada."""
import math
from motor import *

L = 168  # largura de toda cena; o que rola tem período igual a ela ou a um divisor dela

# ---------- peças ----------
def colinas(periodo=L, alto=11, cor="longe", semente=0):
    # Silhueta ondulada que emenda consigo mesma a cada período.
    a = alto
    formas = [
        f"M0,0V{f(-a*.55)}C{f(periodo*.12)},{f(-a*1.05)} {f(periodo*.22)},{f(-a*1.05)} {f(periodo*.34)},{f(-a*.62)}"
        f"S{f(periodo*.52)},{f(-a*.12)} {f(periodo*.64)},{f(-a*.5)}S{f(periodo*.88)},{f(-a*.98)} {f(periodo)},{f(-a*.55)}V0Z"
    ]
    return Forma(formas[0], cor)

def arvore_redonda(x, h=1.0, cor="meio"):
    return Grupo(
        Forma(ret(-0.8, -7*h, 1.6, 7*h), cor),
        Forma(circulo(0, -10.5*h, 4.6*h), cor),
        Forma(circulo(-3.2*h, -8.2*h, 3.0*h), cor),
        Forma(circulo(3.3*h, -8.0*h, 2.7*h), cor),
        x=x)

def pinheiro(x, h=1.0, cor="meio"):
    return Grupo(
        Forma(ret(-0.7, -4*h, 1.4, 4*h), cor),
        Forma(f"M0,{f(-17*h)}L{f(4.2*h)},{f(-9.5*h)}H{f(2.4*h)}L{f(5.4*h)},{f(-3.2*h)}H{f(-5.4*h)}L{f(-2.4*h)},{f(-9.5*h)}H{f(-4.2*h)}Z", cor),
        x=x)

def nuvem(x, y, e=1.0, cor="longe"):
    return Grupo(
        Forma(ret(-9, -3, 18, 6, 3), cor), Forma(circulo(-3, -3.4, 3.6), cor), Forma(circulo(2.6, -4.6, 4.4), cor),
        x=x, y=y, escala=e)

def roda(cx):
    raios = Grupo(*[Grupo(Forma(ret(-0.55, -3.4, 1.1, 6.8, 0.5), "tinta"), giro=g) for g in (0, 60, 120)],
                  anims=[Anim("rotation", 0, 360, 620)])
    return Grupo(
        Forma(circulo(0, 0, 5.2), "tinta"),
        Forma(circulo(0, 0, 3.5), "fundo"),
        raios,
        Forma(circulo(0, 0, 1.25), "tinta"),
        x=cx, y=-5.2)

def carro():
    corpo = ("M-24,-8.2Q-24,-14 -18.5,-14.6L-13.6,-15.2L-9.6,-21.3Q-8.4,-23 -5.6,-23H5.2Q8.2,-23 10,-21.2L15.4,-15.2L20.6,-14.2"
             "Q24.4,-13.2 24.4,-9.4V-7Q24.4,-5.4 22.8,-5.4H-22.4Q-24,-5.4 -24,-7Z")
    return Grupo(
        Grupo(
            Forma(corpo, "corpo"),
            Forma("M-11.4,-15.6L-8.2,-20.6Q-7.6,-21.3 -6.6,-21.3H-1.4V-15.6Z", "meio"),
            Forma("M0.4,-21.3H5Q7.2,-21.3 8.4,-20L12.6,-15.6H0.4Z", "meio"),
            Forma(ret(-0.2, -14.2, 0.5, 7.4), "corpo2"),
            Forma(ret(-6.4, -12.6, 2.6, 0.8, 0.4), "corpo2"),
            Forma(ret(21.2, -12.6, 2.6, 2.2, 0.8), "luz"),
            Forma(ret(-23.8, -12.4, 1.6, 2.4, 0.6), "corpo2"),
            Forma(circulo(-13.5, -5.2, 6.1), "fundo"), Forma(circulo(13.5, -5.2, 6.1), "fundo"),
            anims=[Anim("translateY", 0, -0.7, 460, SUAVE, vaivem=True)]),
        roda(-13.5), roda(13.5))

def rastro():
    def traco(x, y, w, atraso):
        return Forma(ret(x, y, w, 0.9, 0.45), "chao", alfa=0, anims=[Anim("fillAlpha", ms=900, atraso=atraso, quadros=[(0, 0), (.25, .9), (1, 0)])])
    return Grupo(Grupo(traco(-40, -15.5, 9, 0), traco(-36, -10.5, 6, 300), traco(-43, -8, 8, 600),
                       anims=[Anim("translateX", 2, -6, 900, LINEAR)]))

def estrada(y_faixa=5.4):
    faixas = Grupo(*[Forma(ret(x, y_faixa, 9, 1.1, 0.55), "chao") for x in range(-6, L + 24, 21)],
                   anims=[Anim("translateX", 0, -21, 360)])
    return Grupo(Forma(ret(0, 0, L, 14), "longe"), Forma(ret(0, 0, L, 1.1), "chao"), faixas)

def rolando(peca, periodo, ms, copias=2):
    return Grupo(*[Grupo(peca(), x=i * periodo) for i in range(copias)], anims=[Anim("translateX", 0, -periodo, ms)])

def casa():
    janela = Grupo(
        Forma(ret(1.6, -14.6, 11.8, 11.8, 2.4), "luz", alfa=.10, anims=[Anim("fillAlpha", .06, .22, 2600, SUAVE, vaivem=True)]),
        Forma(ret(3.2, -13, 8.6, 8.6, 0.8), "luz", alfa=.92, anims=[Anim("fillAlpha", .78, 1, 2600, SUAVE, vaivem=True)]),
        Forma(ret(7.1, -13, 0.8, 8.6), "corpo"), Forma(ret(3.2, -9.1, 8.6, 0.8), "corpo"),
        Forma(ret(2.4, -4.4, 10.2, 1, 0.5), "corpo2"))
    def fumaca(atraso):
        return Grupo(Forma(circulo(0, 0, 2.2), "meio", alfa=0, anims=[Anim("fillAlpha", ms=4200, atraso=atraso, quadros=[(0, 0), (.18, .9), (.7, .5), (1, 0)])]),
                     x=9.6, y=-33.5, px=0, py=0,
                     anims=[Anim("translateY", -33.5, -49, 4200, SAIDA, atraso=atraso), Anim("translateX", 9.6, 15.5, 4200, LINEAR, atraso=atraso),
                            Anim("scaleX", .6, 1.7, 4200, LINEAR, atraso=atraso), Anim("scaleY", .6, 1.7, 4200, LINEAR, atraso=atraso)])
    return Grupo(
        fumaca(0), fumaca(1400), fumaca(2800),
        Forma(ret(7.6, -30, 4, 8), "corpo2"), Forma(ret(6.8, -31.2, 5.6, 1.6, 0.5), "corpo2"),
        Forma(ret(-15, -18.6, 30, 18.6), "corpo"),
        Forma("M-19.6,-17.4L0,-33.4L19.6,-17.4Q20.6,-16.4 19.4,-16.4H-19.4Q-20.6,-16.4 -19.6,-17.4Z", "corpo2"),
        Forma(circulo(0, -23.2, 2.1), "fundo"),
        janela,
        Forma(ret(-15, -2.2, 30, 2.2), "corpo2"),
        Forma("M-10.6,0V-10.2Q-10.6,-12.4 -8.4,-12.4H-5.2Q-3,-12.4 -3,-10.2V0Z", "fundo"),
        Forma(circulo(-4.6, -5.6, 0.55), "corpo"),
        Forma(ret(-12.2, -1, 10.8, 1, 0.3), "corpo2"))

def arvore_que_balanca(x, h, ms, atraso=0):
    a = arvore_redonda(0, h)
    copa = Grupo(*a.filhos[1:], px=0, py=-7*h, anims=[Anim("rotation", -1.6, 1.6, ms, SUAVE, vaivem=True, atraso=atraso)])
    return Grupo(a.filhos[0], copa, x=x)

def cerca(x0, n):
    return Grupo(*[Forma(ret(x0 + i*4.2, -5.2, 1.3, 5.2, 0.6), "meio") for i in range(n)], Forma(ret(x0 - 0.8, -3.6, n*4.2 - 1.2, 0.9), "meio"))

def grama(xs):
    # Tufos baixos sobre a linha do chão.
    return Grupo(*[Forma(f"M{f(x)},0L{f(x+1)},{f(-2.6 - (i % 2))}L{f(x+2)},0L{f(x+2.8)},{f(-1.8)}L{f(x+3.8)},0Z", "meio") for i, x in enumerate(xs)])

def lua(x, y):
    return Grupo(Forma(circulo(0, 0, 6.2), "corpo2"), Forma(circulo(2.9, -1.9, 5.4), "fundo"), x=x, y=y)

def sol(x, y):
    return Grupo(Forma(circulo(0, 0, 11), "longe", alfa=.6, anims=[Anim("fillAlpha", .25, .8, 3600, SUAVE, vaivem=True)]),
                 Forma(circulo(0, 0, 6.4), "meio"), x=x, y=y)

def estrela(x, y, r, ms, atraso):
    return Forma(circulo(x, y, r), "corpo2", alfa=.5, anims=[Anim("fillAlpha", .15, .9, ms, SUAVE, vaivem=True, atraso=atraso)])

def ceu(tema, y0, centro, astro):
    # Só na cena alta: o que fica acima do horizonte. Posições em fração do quadro.
    x0 = centro - LA / 2
    def px(v): return x0 + v * LA
    def py(v): return -y0 + v * AA
    if tema == "escuro":
        pecas = [lua(px(astro), py(.2))] + [estrela(px(x), py(y), r, ms, at) for x, y, r, ms, at in
                 ((.12, .12, .9, 2300, 0), (.38, .27, .7, 3100, 700), (.58, .09, .8, 2700, 300), (.9, .42, .7, 3400, 1200), (.47, .44, .6, 2900, 1500), (.07, .42, .6, 3300, 900))]
    else:
        pecas = [sol(px(astro), py(.22))]
    return Grupo(*pecas)

def nuvens(y0, centro):
    x0 = centro - LA / 2
    def vai(n, ms, x): return Grupo(n, anims=[Anim("translateX", x0 + x * LA, x0 + x * LA + 10, ms, SUAVE, vaivem=True)])
    return Grupo(vai(nuvem(0, -y0 + .38 * AA, 1.1), 19000, .5), vai(nuvem(0, -y0 + .24 * AA, .7), 23000, .76))

# ---------- cenas ----------
LA, AA, Y0A = 106, 89, 79   # cena alta: mais fechada no assunto que a baixa
LB, AB, Y0B = 140, 58, 46
Y0M = 39

LM, AM = 70, 44               # vinheta do widget de 2x2: só o assunto

def enquadrar(nome, variante, centro, raiz):
    # A cena encosta na borda direita e de baixo do widget; do lado do texto ela some aos poucos.
    if variante == "baixa":
        raiz.x = LB * .56 - centro
        return Cena(nome, LB, AB, Grupo(raiz, Degrade(0, 24, 0, AB)))
    if variante == "alta":
        raiz.x = LA * .54 - centro
        return Cena(nome, LA, AA, Grupo(raiz, Degrade(0, 20, 0, AA)))
    raiz.x = LM / 2 - centro
    return Cena(nome, LM, AM, raiz)

def cena_carro(tema, variante):
    alta = variante == "alta"
    y0 = {"alta": Y0A, "baixa": Y0B, "mini": Y0M}[variante]
    if variante == "mini":
        return enquadrar("carro", variante, 70, Grupo(estrada(3.6), rastro_em(74), Grupo(carro(), x=74), y=y0 - 2))
    fundo = [ceu(tema, y0, 74, .8)] if alta else []
    if alta:
        fundo.append(Grupo(*[Grupo(nuvem(0, 0, e), x=x, y=-y0 + y) for x, y, e in ((30, .36 * AA, 1.1), (30 + L, .36 * AA, 1.1), (104, .52 * AA, .75), (104 + L, .52 * AA, .75))],
                           anims=[Anim("translateX", 0, -L, 60000)]))
        fundo.append(rolando(lambda: colinas(L, 30, "longe"), L, 36000))
        fundo.append(Grupo(rolando(lambda: Forma(colinas(84, 15).d, "meio", alfa=.55), 84, 9000, 3)))
    else:
        fundo.append(rolando(lambda: colinas(L, 17, "longe"), L, 24000))
    def bosque():
        return Grupo(pinheiro(8, .8), arvore_redonda(30, .95), pinheiro(52, 1.05), pinheiro(62, .7), arvore_redonda(98, .8), pinheiro(128, .95), arvore_redonda(150, 1.05))
    return enquadrar("carro", variante, 74, Grupo(*fundo, rolando(bosque, L, 5200), estrada(), rastro_em(74), Grupo(carro(), x=74), y=y0))

def rastro_em(x): return Grupo(rastro(), x=x)

def cena_casa(tema, variante):
    alta = variante == "alta"
    y0 = {"alta": Y0A + 6, "baixa": Y0B + 7, "mini": Y0M + 2}[variante]
    if variante == "mini":
        return enquadrar("casa", variante, 95, Grupo(Forma(ret(66, 0, 64, 1.1, .5), "chao"), arvore_que_balanca(122, 1.0, 3800), Grupo(casa(), x=92), y=y0))
    fundo = [ceu(tema, y0, 92, .2), nuvens(y0, 92)] if alta else []
    fundo.append(colinas(L, 26 if alta else 15, "longe"))
    return enquadrar("casa", variante, 92, Grupo(
        *fundo,
        pinheiro(22, 1.25), pinheiro(34, .9),
        arvore_que_balanca(136, 1.5, 3800), arvore_que_balanca(152, 1.0, 3100, 600),
        Forma(ret(0, 0, L, 14), "longe"), Forma(ret(0, 0, L, 1.1), "chao"),
        grama((8, 66, 112, 124, 160)),
        cerca(44, 5),
        Grupo(casa(), x=92),
        y=y0))


# ---------- lugar do grupo que não é casa ----------
def predios():
    def predio(x, w, h, janelas):
        pecas = [Forma(ret(x, -h, w, h, 0.8), "meio")]
        for (jx, jy) in janelas: pecas.append(Forma(ret(x + jx, -h + jy, 1.8, 1.8, 0.3), "longe"))
        return Grupo(*pecas)
    return Grupo(
        predio(18, 12, 17, [(2.4, 3), (7, 3), (2.4, 8), (7, 8)]),
        predio(32, 9, 25, [(2, 3), (5.4, 3), (2, 8), (5.4, 8), (2, 13), (5.4, 13)]),
        predio(118, 11, 21, [(2.2, 3), (6.6, 3), (2.2, 8), (6.6, 8), (2.2, 13)]),
        predio(131, 14, 14, [(2.6, 3), (8, 3), (2.6, 8), (8, 8)]))

def marcador():
    gota = "M0,0C-2.6,-5.6 -9.4,-12.4 -9.4,-20.6a9.4,9.4 0 1,1 18.8,0C9.4,-12.4 2.6,-5.6 0,0Z"
    return Grupo(
        Forma(elipse(0, 0.6, 17, 3.2), "chao", alfa=0, anims=[Anim("fillAlpha", ms=3200, quadros=[(0, 0), (.35, .32), (1, 0)])]),
        Grupo(Forma(elipse(0, 0.6, 9, 1.9), "chao", alfa=.6), px=0, py=0.6,
              anims=[Anim("scaleX", .82, 1.12, 1600, SUAVE, vaivem=True), Anim("scaleY", .82, 1.12, 1600, SUAVE, vaivem=True)]),
        Grupo(Forma(gota, "corpo"), Forma(circulo(0, -20.6, 3.7), "fundo"),
              anims=[Anim("translateY", -1.2, -4.4, 1600, SUAVE, vaivem=True)]))

def cena_lugar(tema, variante):
    alta = variante == "alta"
    y0 = {"alta": Y0A + 6, "baixa": Y0B + 7, "mini": Y0M + 2}[variante]
    if variante == "mini":
        return enquadrar("lugar", variante, 92, Grupo(Forma(ret(66, 0, 52, 1.1, .5), "chao"), Grupo(marcador(), x=92), y=y0))
    fundo = [ceu(tema, y0, 92, .2), nuvens(y0, 92)] if alta else []
    fundo.append(colinas(L, 22 if alta else 13, "longe"))
    return enquadrar("lugar", variante, 92, Grupo(
        *fundo, predios(),
        arvore_que_balanca(58, 1.15, 3800), arvore_que_balanca(150, .95, 3100, 600), pinheiro(8, 1.0),
        Forma(ret(0, 0, L, 14), "longe"), Forma(ret(0, 0, L, 1.1), "chao"),
        grama((4, 44, 70, 108, 160)),
        Grupo(marcador(), x=92),
        y=y0))

# ---------- a pé ----------
def amostras(fn, fase, n=16):
    return [(i / n, fn(((i / n) + fase) % 1.0)) for i in range(n + 1)]

def capsula(comprimento, largura, cor):
    return Forma(ret(-largura / 2, -largura / 2, largura, comprimento + largura, largura / 2), cor)

def caminhante(ms=980):
    # Ângulo positivo gira no sentido horário: perna para trás. A pessoa anda para a direita.
    def coxa(p): return 26 * math.cos(2 * math.pi * p) * -1          # começa à frente (-26), vai para trás (+26) e volta
    def canela(p):                                                    # dobra o joelho só enquanto a perna volta para a frente
        if p < .5: return 4 + 8 * math.sin(math.pi * p / .5)
        return 4 + 52 * math.sin(math.pi * (p - .5) / .5) ** 1.4
    def braco(p): return 22 * math.cos(2 * math.pi * p)
    def antebraco(p): return -16 - 10 * math.sin(2 * math.pi * p) ** 2
    def perna(fase, cor):
        pe = Forma(ret(-1.3, 6.6, 4.6, 2.3, 1.1), cor)
        baixo = Grupo(capsula(7.2, 2.5, cor), pe, y=7.4, anims=[Anim("rotation", ms=ms, quadros=amostras(canela, fase))])
        return Grupo(capsula(7.4, 2.9, cor), baixo, x=0, y=-16.4, anims=[Anim("rotation", ms=ms, quadros=amostras(coxa, fase))])
    def membro_de_cima(fase, cor):
        baixo = Grupo(capsula(5.2, 2.0, cor), y=5.6, anims=[Anim("rotation", ms=ms, quadros=amostras(antebraco, fase))])
        return Grupo(capsula(5.6, 2.3, cor), baixo, x=0.2, y=-27.6, anims=[Anim("rotation", ms=ms, quadros=amostras(braco, fase))])
    tronco = Forma(ret(-3.1, -30, 6.2, 14.6, 3.1), "corpo2")
    cabeca = Forma(circulo(0.9, -34.6, 3.5), "corpo")
    mochila = Forma(ret(-5.8, -28.8, 3.8, 9, 1.7), "chao")
    corpo = Grupo(membro_de_cima(.5, "chao"), perna(.5, "chao"), mochila, tronco, cabeca, perna(0, "corpo"), membro_de_cima(0, "corpo"),
                  giro=4, px=0, py=-16,
                  anims=[Anim("translateY", ms=ms // 2, quadros=[(0, 0.2), (.25, -0.9), (.5, 0.2), (.75, 0.9), (1, 0.2)])])
    return corpo

def cena_andando(tema, variante):
    alta = variante == "alta"
    y0 = {"alta": Y0A + 6, "baixa": Y0B + 7, "mini": Y0M + 2}[variante]
    def tufos(): return grama((6, 38, 61, 97, 126, 150))
    chao = [Forma(ret(0, 0, L, 14), "longe"), Forma(ret(0, 0, L, 1.1), "chao")]
    if variante == "mini":
        return enquadrar("andando", variante, 74, Grupo(Forma(ret(48, 0, 52, 1.1, .5), "chao"), rolando(tufos, L, 9000), Grupo(caminhante(), x=74), y=y0))
    fundo = [ceu(tema, y0, 74, .8)] if alta else []
    fundo.append(rolando(lambda: colinas(L, 26 if alta else 15, "longe"), L, 60000))
    def bosque():
        return Grupo(pinheiro(10, 1.2), arvore_redonda(34, 1.35), pinheiro(60, .9), arvore_redonda(104, 1.0), pinheiro(128, 1.3), pinheiro(140, .95))
    return enquadrar("andando", variante, 74, Grupo(*fundo, rolando(bosque, L, 22000), *chao, rolando(tufos, L, 9000), Grupo(caminhante(), x=74), y=y0))


# ---------- sem movimento: só a paisagem ----------
def cena_parada(tema, variante):
    alta = variante == "alta"
    y0 = {"alta": Y0A + 6, "baixa": Y0B + 7, "mini": Y0M + 2}[variante]
    fundo = [ceu(tema, y0, 92, .2), nuvens(y0, 92)] if alta else []
    fundo.append(colinas(L, 22 if alta else 13, "longe"))
    c = enquadrar("parada", variante, 92, Grupo(
        *fundo,
        pinheiro(30, 1.0), arvore_redonda(58, 1.15), pinheiro(112, 1.25), pinheiro(124, .85), arvore_redonda(150, .95),
        Forma(ret(0, 0, L, 14), "longe"), Forma(ret(0, 0, L, 1.1), "chao"),
        grama((4, 44, 78, 96, 160)),
        y=y0))
    def parar(g):
        if isinstance(g, Degrade): return
        g.anims = []
        for x in getattr(g, "filhos", []): parar(x)
    parar(c.raiz)
    return c

CENAS = {"carro": cena_carro, "casa": cena_casa, "lugar": cena_lugar, "andando": cena_andando, "parada": cena_parada}

VARIANTES = ("mini", "baixa", "alta")

if __name__ == "__main__":
    # Conferência visual sem aparelho: python3 cenas.py 0 500 1000 gera um PNG por cena, variante e tema
    # em cada instante (ms). Precisa do rsvg-convert.
    import subprocess, sys
    for nome, fn in CENAS.items():
        for v in VARIANTES:
            for tema in ("escuro", "claro"):
                for t in [int(x) for x in sys.argv[1:]] or [0]:
                    arq = f"previa-{nome}-{v}-{tema}-{t}"
                    open(arq + ".svg", "w").write(fn(tema, v).svg(tema, t, zoom=5))
                    subprocess.run(["rsvg-convert", arq + ".svg", "-o", arq + ".png"], check=True)
