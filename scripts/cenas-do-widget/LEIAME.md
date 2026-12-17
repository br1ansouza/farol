# Cenas do widget de pessoa

Os desenhos animados do widget de pessoa (`frontend/android/app/src/main/res/drawable*/cena_*.xml`)
e os layouts que os põem para rodar (`layout/widget_cena_*.xml`) são escritos por estes scripts.
Para mudar uma cena, edite `cenas.py` e rode:

```
python3 emitir.py
```

- `motor.py`: grupos, formas e animações, e a escrita do `AnimatedVectorDrawable`.
- `cenas.py`: as cenas e as peças de que são feitas (casa, carro, caminhante, árvores, céu).
- `emitir.py`: grava os arquivos no projeto Android e limita quanto tempo cada cena roda.

Para ver uma cena sem aparelho, `python3 cenas.py 0 500 1000` gera um PNG por cena em cada
instante (em ms); precisa do `rsvg-convert`.

Cada cena tem três formatos: vinheta (widget de 2x2), friso (uma linha de altura) e alta, com
céu de dia e de noite (duas linhas). A proporção do friso e da cena alta também está em
`Quadro.kt` (`PROPORCAO_DA_CENA_*`): mudou aqui, mude lá.
