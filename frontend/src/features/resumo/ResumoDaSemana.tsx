import { type CSSProperties, useCallback, useEffect, useMemo, useRef, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { Botao } from '@/components/Botao';
import { Tela } from '@/components/Tela';
import { mensagemDe } from '@/lib/acesso';
import { useContagem } from '@/lib/animacao';
import { distancia, duracao, trajeto, velocidade } from '@/lib/estado';
import { type Aparelho, buscarGrupo, buscarPercursosDoPeriodo, type Percurso } from '@/lib/grupo';
import { periodoDaSemana, type ResumoDaSemana as Resumo, resumirSemana } from '@/lib/resumo';

const diaDaSemana = new Intl.DateTimeFormat('pt-BR', { weekday: 'short' });
const diaPorExtenso = new Intl.DateTimeFormat('pt-BR', { weekday: 'long', day: 'numeric' });
const diaDoMes = new Intl.DateTimeFormat('pt-BR', { day: 'numeric', month: 'short' });

const ordem = (indice: number) => ({ '--ordem': indice }) as CSSProperties;

/**
 * A semana do grupo: quanto se rodou, em que dias, quem rodou mais e para onde.
 * É onde cai quem toca na notificação de domingo, depois do desbloqueio.
 */
export function ResumoDaSemana({ aoVoltar }: { aoVoltar: () => void }) {
  const agora = useMemo(() => new Date(), []);
  const [dados, setDados] = useState<{ percursos: Percurso[]; aparelhos: Aparelho[] } | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const vez = useRef(0);

  const buscar = useCallback(() => {
    vez.current += 1;
    const esta = vez.current;
    const { de, ate } = periodoDaSemana(agora);
    setErro(null);

    Promise.all([buscarPercursosDoPeriodo(de, ate), buscarGrupo()])
      .then(([percursos, grupo]) => {
        if (esta === vez.current) setDados({ percursos, aparelhos: grupo.aparelhos });
      })
      .catch((falha) => {
        if (esta === vez.current) setErro(mensagemDe(falha));
      });
  }, [agora]);

  useEffect(buscar, [buscar]);

  const resumo = useMemo(
    () => (dados ? resumirSemana(dados.percursos, dados.aparelhos, agora) : null),
    [dados, agora],
  );
  const { de } = periodoDaSemana(agora);

  return (
    <Tela titulo="Resumo da semana" aoVoltar={aoVoltar}>
      <p className="-mt-5 text-caption text-ink-soft">
        {diaDoMes.format(de)} a {diaDoMes.format(agora)}
      </p>

      {erro ? (
        <div role="alert" className="flex animate-subir flex-col items-start gap-3">
          <p className="text-body text-ink">{erro}</p>
          <Botao onClick={buscar}>Tentar de novo</Botao>
        </div>
      ) : !resumo ? (
        <div
          role="status"
          aria-label="Buscando a semana"
          className="flex animate-respirar flex-col gap-4"
        >
          <span className="h-20 w-2/3 rounded-2xl bg-surface" />
          <span className="h-40 rounded-2xl bg-surface" />
          <span className="h-24 rounded-2xl bg-surface" />
        </div>
      ) : resumo.viagens === 0 ? (
        <p className="animate-subir text-body text-ink-soft">
          Ninguém do grupo saiu do lugar nesta semana, ou os aparelhos não registraram.
        </p>
      ) : (
        <Conteudo resumo={resumo} />
      )}
    </Tela>
  );
}

function Conteudo({ resumo }: { resumo: Resumo }) {
  const metros = useContagem(resumo.metros, 900);
  const [dia, setDia] = useState(resumo.dias.length - 1);
  const maisCheio = Math.max(...resumo.dias.map(({ metros }) => metros), 1);
  const escolhido = resumo.dias[dia];
  const lider = resumo.pessoas[0]?.metros || 1;

  return (
    <div className="flex flex-col gap-8">
      <section className="animate-subir">
        <p className="font-semibold text-[3.25rem] text-ink leading-none tabular-nums">
          {distancia(metros)}
        </p>
        <p className="pt-2 text-body text-ink-soft tabular-nums">
          em {resumo.viagens} {resumo.viagens === 1 ? 'viagem' : 'viagens'} ·{' '}
          {duracao(resumo.segundos)} a caminho
        </p>
      </section>

      {/* Um dia por barra. A barra cresce de baixo para cima, uma depois da outra. */}
      <section style={ordem(1)} className="animate-subir [animation-delay:calc(var(--ordem)*70ms)]">
        <div className="flex h-36 items-end gap-2">
          {resumo.dias.map(({ inicio, metros }, indice) => (
            <button
              key={inicio.toISOString()}
              type="button"
              aria-pressed={indice === dia}
              aria-label={`${diaPorExtenso.format(inicio)}: ${distancia(metros)}`}
              onClick={() => setDia(indice)}
              className="group flex h-full min-w-0 flex-1 flex-col justify-end gap-2"
            >
              <span
                style={
                  {
                    '--altura': Math.max(metros / maisCheio, 0.03),
                    ...ordem(indice),
                  } as CSSProperties
                }
                className="h-[calc(var(--altura)*100%)] origin-bottom animate-crescer rounded-lg bg-raised transition-colors duration-200 [animation-delay:calc(var(--ordem)*60ms+150ms)] group-aria-pressed:bg-ink"
              />
              <span className="text-center text-caption text-ink-faint uppercase group-aria-pressed:text-ink">
                {diaDaSemana.format(inicio).slice(0, 3)}
              </span>
            </button>
          ))}
        </div>
        {escolhido && (
          <p className="pt-3 text-body text-ink first-letter:uppercase tabular-nums">
            {diaPorExtenso.format(escolhido.inicio)}: {distancia(escolhido.metros)}
            <span className="text-ink-soft">
              {' '}
              em {escolhido.viagens} {escolhido.viagens === 1 ? 'viagem' : 'viagens'}
            </span>
          </p>
        )}
      </section>

      <section className="flex flex-col gap-4">
        <h2 className="text-caption text-ink-faint uppercase tracking-wide">Quem rodou mais</h2>
        {resumo.pessoas.map((pessoa, indice) => (
          <div
            key={pessoa.aparelho_id}
            style={ordem(indice + 2)}
            className="flex animate-subir items-center gap-3 [animation-delay:calc(var(--ordem)*70ms)]"
          >
            <Avatar
              aparelhoId={pessoa.aparelho_id}
              nome={pessoa.nome}
              fotoHash={pessoa.foto_hash}
              tamanho={44}
            />
            <div className="min-w-0 flex-1">
              <p className="flex items-baseline justify-between gap-3">
                <span className="min-w-0 truncate font-medium text-body text-ink">
                  {pessoa.nome}
                  {pessoa.este && <span className="text-ink-faint"> · você</span>}
                </span>
                <span className="shrink-0 font-semibold text-body text-ink tabular-nums">
                  {distancia(pessoa.metros)}
                </span>
              </p>
              <span className="my-1.5 block h-1.5 overflow-hidden rounded-full bg-surface">
                <span
                  style={{ '--largura': pessoa.metros / lider, ...ordem(indice) } as CSSProperties}
                  className="block h-full w-[calc(var(--largura)*100%)] origin-left animate-[crescer-de-lado_800ms_var(--ease-saida)_both] rounded-full bg-ink [animation-delay:calc(var(--ordem)*90ms+250ms)]"
                />
              </span>
              <p className="text-caption text-ink-soft tabular-nums">
                {pessoa.viagens === 0
                  ? 'Não saiu do lugar'
                  : [
                      `${pessoa.viagens} ${pessoa.viagens === 1 ? 'viagem' : 'viagens'}`,
                      duracao(pessoa.segundos),
                      pessoa.a_pe_m >= 100 ? `${distancia(pessoa.a_pe_m)} a pé` : null,
                      pessoa.maxima_ms === null ? null : `máx. ${velocidade(pessoa.maxima_ms)}`,
                    ]
                      .filter((parte) => parte !== null)
                      .join(' · ')}
              </p>
            </div>
          </div>
        ))}
      </section>

      {(resumo.maior || resumo.destinos.length > 0) && (
        <section className="flex animate-subir flex-col gap-3 [animation-delay:400ms]">
          <h2 className="text-caption text-ink-faint uppercase tracking-wide">Destaques</h2>
          {resumo.maior && (
            <p className="rounded-2xl border border-hairline bg-surface p-4 text-body text-ink">
              <span className="block text-caption text-ink-faint">Maior viagem</span>
              {resumo.maior.aparelho}: {trajeto(resumo.maior.origem, resumo.maior.destino)},{' '}
              <span className="font-semibold tabular-nums">
                {distancia(resumo.maior.distancia_m)}
              </span>
            </p>
          )}
          {resumo.destinos.length > 0 && (
            <ul className="flex flex-wrap gap-2">
              {resumo.destinos.map(({ lugar, vezes }) => (
                <li
                  key={lugar}
                  className="rounded-full border border-hairline px-3 py-1.5 text-caption text-ink tabular-nums"
                >
                  {lugar} <span className="text-ink-faint">× {vezes}</span>
                </li>
              ))}
            </ul>
          )}
        </section>
      )}
    </div>
  );
}
