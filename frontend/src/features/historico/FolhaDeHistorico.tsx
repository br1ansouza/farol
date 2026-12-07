import { useEffect, useMemo, useState } from 'react';

import { mensagemDe } from '@/lib/acesso';
import { resumo, trajeto } from '@/lib/estado';
import { type Aparelho, buscarHistorico, type PercursoDoDia } from '@/lib/grupo';
import { mapa } from '@/lib/mapa';

interface Props {
  aparelho: Aparelho;
  aoVoltar: () => void;
}

const DIAS_PADRAO = 10;

const rotuloDoDia = new Intl.DateTimeFormat('pt-BR', {
  weekday: 'short',
  day: '2-digit',
  month: '2-digit',
});
const hora = new Intl.DateTimeFormat('pt-BR', { hour: '2-digit', minute: '2-digit' });

/** Começo do dia local, `atras` dias antes de hoje. */
function inicioDoDia(atras: number): Date {
  const dia = new Date();
  dia.setHours(0, 0, 0, 0);
  dia.setDate(dia.getDate() - atras);
  return dia;
}

/** Linha do tempo de um aparelho: escolhe o dia, vê o trajeto no mapa e os percursos dele. */
export function FolhaDeHistorico({ aparelho, aoVoltar }: Props) {
  const [atras, setAtras] = useState(0);
  const [dias, setDias] = useState(DIAS_PADRAO);
  const [percursos, setPercursos] = useState<PercursoDoDia[] | null>(null);
  const [semTrajeto, setSemTrajeto] = useState(false);
  const [erro, setErro] = useState<string | null>(null);

  const opcoes = useMemo(() => Array.from({ length: dias }, (_, indice) => indice), [dias]);

  useEffect(() => {
    let ativo = true;
    setPercursos(null);
    setErro(null);

    const de = inicioDoDia(atras);
    const ate = inicioDoDia(atras - 1);
    buscarHistorico(aparelho.id, de, ate)
      .then(async (historico) => {
        if (!ativo) return;
        setDias(historico.dias);
        setPercursos(historico.percursos);
        setSemTrajeto(historico.pontos.length < 2);
        await mapa.definirTracado({ pontos: historico.pontos });
      })
      .catch((falha) => {
        if (ativo) setErro(mensagemDe(falha));
      });

    return () => {
      ativo = false;
    };
  }, [aparelho.id, atras]);

  // Saiu do histórico: o traçado do dia sai do mapa.
  useEffect(() => () => void mapa.definirTracado({ pontos: [] }), []);

  return (
    <div className="flex flex-col gap-3 pb-4">
      <div className="flex items-center justify-between gap-3">
        <h2 className="min-w-0 truncate font-medium text-body text-ink">{aparelho.nome}</h2>
        <button
          type="button"
          onClick={aoVoltar}
          className="-mr-3 min-h-12 shrink-0 px-3 text-body text-ink-soft active:opacity-70"
        >
          Fechar
        </button>
      </div>

      <div className="-mx-5 flex gap-2 overflow-x-auto px-5 pb-1">
        {opcoes.map((dia) => (
          <button
            key={dia}
            type="button"
            aria-pressed={dia === atras}
            onClick={() => setAtras(dia)}
            className="min-h-12 shrink-0 rounded-lg border border-hairline px-3 text-body text-ink-soft aria-pressed:border-ink aria-pressed:text-ink"
          >
            {dia === 0 ? 'Hoje' : dia === 1 ? 'Ontem' : rotuloDoDia.format(inicioDoDia(dia))}
          </button>
        ))}
      </div>

      {erro && <p className="text-body text-ink">{erro}</p>}

      {percursos && semTrajeto && (
        <p className="text-body text-ink-soft">Sem deslocamento registrado neste dia.</p>
      )}

      {percursos && percursos.length > 0 && (
        <ul className="divide-y divide-hairline border-hairline border-t">
          {percursos.map((percurso) => (
            <li key={percurso.id} className="flex min-h-14 flex-col justify-center gap-0.5 py-2">
              <span className="text-body text-ink">
                {hora.format(new Date(percurso.inicio_em))} ·{' '}
                {trajeto(percurso.origem, percurso.destino)}
              </span>
              <span className="text-caption text-ink-soft tabular-nums">{resumo(percurso)}</span>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
