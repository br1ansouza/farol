"""Escreve os desenhos animados e os layouts das cenas do widget de pessoa em frontend/android. Uso: python3 emitir.py"""
import os
from cenas import CENAS
# A cena roda por um tempo cada vez que a tela inicial aparece e depois descansa: em casa é o dia inteiro.
DURA = {"parada": 1, "casa": 12000, "lugar": 12000, "carro": 24000, "andando": 24000}
RES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "frontend", "android", "app", "src", "main", "res")
NOMES = {"parada": "sem movimento, só a paisagem", "carro": "em veículo", "casa": "em casa", "lugar": "em um lugar do grupo", "andando": "a pé"}
os.makedirs(f"{RES}/drawable-night", exist_ok=True)
os.makedirs(f"{RES}/animator", exist_ok=True)
for antigo in os.listdir(f"{RES}/animator"):
    if antigo.startswith("cena_"): os.remove(f"{RES}/animator/{antigo}")

def gravar(caminho, cena, comentario):
    open(caminho, "w").write(cena.avd(comentario))
    for arquivo, xml in cena.animadores.items(): open(f"{RES}/animator/{arquivo}.xml", "w").write(xml)

for nome, fn in CENAS.items():
    base = f"Gerado por scripts/cenas-do-widget (edite lá). Cena do widget de pessoa, {NOMES[nome]}"
    variantes = ("baixa", "alta") if nome == "parada" else ("mini", "baixa", "alta")
    if "mini" in variantes:
        gravar(f"{RES}/drawable/cena_{nome}_mini.xml", fn("claro", "mini").limitar(DURA[nome]), f"{base}: vinheta para o widget de 2x2.")
    gravar(f"{RES}/drawable/cena_{nome}_baixa.xml", fn("claro", "baixa").limitar(DURA[nome]), f"{base}: friso para o widget de uma linha de altura.")
    gravar(f"{RES}/drawable/cena_{nome}_alta.xml", fn("claro", "alta").limitar(DURA[nome]), f"{base}: versão com céu de dia, para o widget alto.")
    gravar(f"{RES}/drawable-night/cena_{nome}_alta.xml", fn("escuro", "alta").limitar(DURA[nome]), f"{base}: versão com céu de noite, para o widget alto.")
    if nome == "parada": continue
    for v in variantes:
        open(f"{RES}/layout/widget_cena_{nome}_{v}.xml", "w").write(f'''<?xml version="1.0" encoding="utf-8"?>
<!-- A barra de progresso é o que o launcher anima sozinho: ela põe a cena para rodar enquanto está visível. -->
<ProgressBar xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/cena"
    style="@android:style/Widget.ProgressBar"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:layout_gravity="bottom"
    android:importantForAccessibility="no"
    android:indeterminateDrawable="@drawable/cena_{nome}_{v}"
    android:indeterminateOnly="true"
    android:maxWidth="400dp"
    android:maxHeight="400dp"
    android:minWidth="0dp"
    android:minHeight="0dp" />
''')

open(f"{RES}/layout/widget_cena_parada.xml", "w").write('''<?xml version="1.0" encoding="utf-8"?>
<!-- Cena sem movimento: a paisagem de quem está parado, ou qualquer cena para quem pediu ao Android para remover animações. -->
<ImageView xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/cena"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:layout_gravity="bottom"
    android:importantForAccessibility="no" />
''')
