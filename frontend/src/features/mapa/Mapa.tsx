import { ChevronDown, ChevronUp, Menu, Minus, Plus, Scan } from 'lucide-react';
import { type ReactNode, useCallback, useEffect, useMemo, useRef, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { EstadoDoServidor } from '@/components/EstadoDoServidor';
import { FolhaDeHistorico } from '@/features/historico/FolhaDeHistorico';
import { FolhaDeLugares } from '@/features/lugares/FolhaDeLugares';
import { CompositorDeRecado } from '@/features/recados/CompositorDeRecado';
import { RecadosRecebidos } from '@/features/recados/RecadosRecebidos';
import { acesso, ForaDoGrupo } from '@/lib/acesso';
import { descrever, situacao } from '@/lib/estado';
import {
  type Aparelho,
  buscarGrupo,
  buscarLugares,
  buscarPercursos,
  type Grupo,
  grupoEmCache,
  guardar,
  type Lugar,
  lugaresEmCache,
  type Percurso,
  percursosEmCache,
  type Recado,
} from '@/lib/grupo';
import { localizacao } from '@/lib/localizacao';
import { mapa } from '@/lib/mapa';
import { useEstadoDoServidor } from '@/lib/servidor';
import { acompanharGrupo } from '@/lib/tempoReal';

import { CartaoDoAparelho } from './CartaoDoAparelho';
import { type Destino, Gaveta } from './Gaveta';
import { MapaGl } from './MapaGl';

interface Props {
  servidor: string;
  aoSairDoGrupo: () => void;
  aoAbrirGrupo: () => void;
  aoAbrirDiagnostico: () => void;
  aoAbrirPerfil: () => void;
  aoPedirPermissoes: () => void;
  aoAbrirAtualizacao: () => void;
  aoAbrirResumo: () => void;
}

type Aba = 'aparelhos' | 'lugares';

const abas: { aba: Aba; rotulo: string }[] = [
  { aba: 'aparelhos', rotulo: 'Aparelhos' },
  { aba: 'lugares', rotulo: 'Lugares' },
];

// Com o servidor acordando, o app tenta de novo sozinho neste intervalo.
const NOVA_TENTATIVA_MS = 5000;
// Os tempos relativos ("há 5 min") andam sozinhos, sem depender de posição nova.
const RELOGIO_MS = 30_000;
const ZOOM_NA_PESSOA = 16;

export function Mapa({
  servidor,
  aoSairDoGrupo,
  aoAbrirGrupo,
  aoAbrirDiagnostico,
  aoAbrirPerfil,
  aoPedirPermissoes,
  aoAbrirAtualizacao,
  aoAbrirResumo,
}: Props) {
  // Abre com o último estado conhecido de cada aparelho; o servidor atualiza por trás.
  const [grupo, setGrupo] = useState<Grupo | null>(grupoEmCache);
  const [lugares, setLugares] = useState<Lugar[]>(lugaresEmCache);
  const [percursos, setPercursos] = useState<Percurso[]>(percursosEmCache);
  const [agora, setAgora] = useState(Date.now);

  const [selecionado, setSelecionado] = useState<string | null>(null);
  const [aberta, setAberta] = useState(false);
  const [minimizada, setMinimizada] = useState(false);
  const [aba, setAba] = useState<Aba>('aparelhos');
  const [criandoLugar, setCriandoLugar] = useState(false);
  const [historicoDe, setHistoricoDe] = useState<string | null>(null);
  const [menu, setMenu] = useState(false);
  const [recadoPara, setRecadoPara] = useState<string | null>(null);
  const [recados, setRecados] = useState<Recado[]>([]);
  // Nulo enquanto não se sabe: o aviso só aparece com a certeza de que está desligado.
  const [compartilhando, setCompartilhando] = useState<boolean | null>(null);

  const estadoDoServidor = useEstadoDoServidor();
  const folha = useRef<HTMLElement>(null);
  const [alturaDaFolhaPx, setAlturaDaFolhaPx] = useState(0);

  const aparelhos = useMemo(() => grupo?.aparelhos ?? [], [grupo]);
  const escolhido = aparelhos.find((aparelho) => aparelho.id === selecionado);
  const emHistorico = aparelhos.find((aparelho) => aparelho.id === historicoDe);
  const destinatario = aparelhos.find((aparelho) => aparelho.id === recadoPara);

  // Quem busca os recados é o código nativo, que também mostra a notificação do
  // Android. Aqui chega o que foi buscado, uma vez só, e fica na tela até ser fechado.
  useEffect(() => {
    const ouvinte = acesso.addListener('recados', ({ mensagens }) => {
      if (mensagens.length > 0) setRecados((atuais) => [...atuais, ...mensagens]);
    });
    return () => {
      void ouvinte.then((o) => o.remove());
    };
  }, []);

  const conferirRecados = useCallback(() => {
    // Sem conexão os recados ficam no servidor e chegam na próxima conferência.
    acesso.conferirRecados().catch(() => undefined);
  }, []);

  const atualizar = useCallback(async () => {
    try {
      const [novoGrupo, novosLugares, novosPercursos] = await Promise.all([
        buscarGrupo(),
        buscarLugares(),
        buscarPercursos(),
      ]);
      setGrupo(novoGrupo);
      setLugares(novosLugares);
      setPercursos(novosPercursos);
      setAgora(Date.now());
    } catch (falha) {
      // Sem conexão não é erro para a pessoa resolver: o aviso do servidor explica
      // e o que está na tela continua valendo.
      if (falha instanceof ForaDoGrupo) aoSairDoGrupo();
    }
  }, [aoSairDoGrupo]);

  // Dados: busca ao abrir e ao voltar para o app; o canal entrega as mudanças no meio.
  useEffect(() => {
    const aoVoltar = () => {
      if (document.visibilityState !== 'visible') return;
      void atualizar();
      conferirRecados();
      void localizacao.diagnostico().then(({ ativo }) => setCompartilhando(ativo));
    };
    aoVoltar();
    document.addEventListener('visibilitychange', aoVoltar);

    const parar = acompanharGrupo(servidor, {
      aoMudarEstado: (id, estado) => {
        setAgora(Date.now());
        setGrupo(
          (atual) =>
            atual &&
            guardar({
              ...atual,
              // Posição nova quer dizer que voltou a compartilhar.
              aparelhos: atual.aparelhos.map((a) =>
                a.id === id ? { ...a, estado, pausado: false } : a,
              ),
            }),
        );
      },
      aoPausar: (id, pausado) =>
        setGrupo(
          (atual) =>
            atual &&
            guardar({
              ...atual,
              aparelhos: atual.aparelhos.map((a) => (a.id === id ? { ...a, pausado } : a)),
            }),
        ),
      aoSairAparelho: () => void atualizar(),
      aoTerminarPercurso: () => void atualizar(),
      aoChegarRecado: conferirRecados,
    });

    return () => {
      document.removeEventListener('visibilitychange', aoVoltar);
      parar();
    };
  }, [atualizar, conferirRecados, servidor]);

  useEffect(() => {
    if (estadoDoServidor === 'pronto') return;
    const tentativa = window.setInterval(() => void atualizar(), NOVA_TENTATIVA_MS);
    return () => window.clearInterval(tentativa);
  }, [estadoDoServidor, atualizar]);

  useEffect(() => {
    const relogio = window.setInterval(() => {
      if (document.visibilityState === 'visible') setAgora(Date.now());
    }, RELOGIO_MS);
    return () => window.clearInterval(relogio);
  }, []);

  // O mapa ocupa a tela inteira por trás da folha; a altura dela vira margem,
  // para o centro útil do mapa ficar na parte visível.
  useEffect(() => {
    const elemento = folha.current;
    if (!elemento) return;
    const medir = () => setAlturaDaFolhaPx(elemento.getBoundingClientRect().height);
    medir();
    const observador = new ResizeObserver(medir);
    observador.observe(elemento);
    return () => observador.disconnect();
  }, []);

  useEffect(() => {
    mapa.definirLugares({
      lugares: lugares.map(({ lat, lon, raio_m }) => ({ lat, lon, raioM: raio_m })),
    });
  }, [lugares]);

  // Escolher alguém aproxima o mapa dele. A posição entra só na hora da escolha:
  // depois disso a câmera é de quem está olhando.
  const posicaoDoEscolhido = useRef<{ lat: number; lon: number } | null>(null);
  posicaoDoEscolhido.current = escolhido?.estado ?? null;
  useEffect(() => {
    const posicao = posicaoDoEscolhido.current;
    if (selecionado && posicao) {
      mapa.focar({ lat: posicao.lat, lon: posicao.lon, zoom: ZOOM_NA_PESSOA });
    }
  }, [selecionado]);

  const escolher = (aparelho: Aparelho) => {
    setHistoricoDe(null);
    setAberta(false);
    setSelecionado(aparelho.id);
  };

  const verTodos = () => {
    setRecadoPara(null);
    setSelecionado(null);
    setHistoricoDe(null);
    mapa.enquadrarTodos();
  };

  const irPara = (destino: Destino) => {
    setMenu(false);
    if (destino === 'grupo') return aoAbrirGrupo();
    if (destino === 'diagnostico') return aoAbrirDiagnostico();
    if (destino === 'perfil') return aoAbrirPerfil();
    if (destino === 'atualizacao') return aoAbrirAtualizacao();
    if (destino === 'resumo') return aoAbrirResumo();
    setSelecionado(null);
    setHistoricoDe(null);
    setCriandoLugar(false);
    setAba(destino);
    setMinimizada(false);
    setAberta(true);
  };

  const alturaDaFolha = criandoLugar || emHistorico ? 'h-[62dvh]' : aberta ? 'h-[56dvh]' : 'h-auto';

  return (
    <main className="relative h-dvh overflow-hidden">
      <MapaGl
        aparelhos={aparelhos}
        agora={agora}
        selecionado={selecionado}
        margemInferior={alturaDaFolhaPx}
        aoEscolher={(id) => {
          setHistoricoDe(null);
          setAberta(false);
          setSelecionado(id);
        }}
      />

      {/* No topo, sempre: primeiro os avisos, depois o botão do menu. */}
      <div className="pointer-events-none absolute inset-x-0 top-[calc(env(safe-area-inset-top)+12px)] z-10 flex flex-col gap-3 px-4">
        <div className="pointer-events-auto empty:hidden">
          <EstadoDoServidor aoTentar={() => void atualizar()} />
        </div>
        {compartilhando === false && (
          <div className="pointer-events-auto flex items-center gap-3 rounded-2xl border border-hairline bg-bg px-4 py-3 shadow-lg">
            <p className="min-w-0 flex-1 text-body text-ink">
              Este aparelho não está compartilhando a localização.
            </p>
            <button
              type="button"
              onClick={aoPedirPermissoes}
              className="min-h-12 shrink-0 rounded-lg bg-ink px-4 font-medium text-bg text-body active:opacity-70"
            >
              Ativar
            </button>
          </div>
        )}
        <div className="pointer-events-auto empty:hidden">
          <RecadosRecebidos
            recados={recados}
            aoFechar={(id) => setRecados((atuais) => atuais.filter((recado) => recado.id !== id))}
            aoResponder={(aparelhoId) => {
              setRecados((atuais) => atuais.filter((recado) => recado.de_id !== aparelhoId));
              setHistoricoDe(null);
              setSelecionado(aparelhoId);
              setRecadoPara(aparelhoId);
            }}
          />
        </div>
        <BotaoDoMapa rotulo="Abrir menu" aoTocar={() => setMenu(true)}>
          <Menu size={22} aria-hidden="true" />
        </BotaoDoMapa>
      </div>

      {/* Controles do mapa no canto de baixo, ao alcance do polegar, logo acima da folha. */}
      <div
        style={{ bottom: alturaDaFolhaPx + 12 }}
        className="absolute right-4 z-10 flex flex-col overflow-hidden rounded-2xl border border-hairline bg-bg shadow-lg"
      >
        <BotaoDeControle rotulo="Aproximar" aoTocar={() => mapa.aproximar()}>
          <Plus size={22} aria-hidden="true" />
        </BotaoDeControle>
        <BotaoDeControle rotulo="Afastar" aoTocar={() => mapa.afastar()}>
          <Minus size={22} aria-hidden="true" />
        </BotaoDeControle>
        <BotaoDeControle rotulo="Mostrar todos no mapa" aoTocar={verTodos}>
          <Scan size={20} aria-hidden="true" />
        </BotaoDeControle>
      </div>

      {criandoLugar && (
        // Mira no centro da área visível do mapa: é ali que o lugar novo será criado.
        <span
          aria-hidden="true"
          style={{ top: `calc((100% - ${alturaDaFolhaPx}px) / 2)` }}
          className="pointer-events-none absolute left-1/2 z-10 size-6 -translate-x-1/2 -translate-y-1/2 rounded-full border-2 border-ink bg-bg/60"
        >
          <span className="absolute top-1/2 left-1/2 size-1.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-ink" />
        </span>
      )}

      <section
        ref={folha}
        className={`absolute inset-x-0 bottom-0 z-10 flex ${alturaDaFolha} flex-col rounded-t-2xl border-hairline border-t bg-bg pb-[env(safe-area-inset-bottom)]`}
      >
        {destinatario ? (
          <CompositorDeRecado para={destinatario} aoFechar={() => setRecadoPara(null)} />
        ) : emHistorico ? (
          <FolhaDeHistorico
            aparelho={emHistorico}
            agora={agora}
            aoVoltar={() => setHistoricoDe(null)}
          />
        ) : escolhido ? (
          <div className="pt-4">
            <CartaoDoAparelho
              aparelho={escolhido}
              agora={agora}
              aoFechar={verTodos}
              aoVerHistorico={() => setHistoricoDe(escolhido.id)}
              aoMandarRecado={() => setRecadoPara(escolhido.id)}
              percursos={percursos.filter((percurso) => percurso.aparelho_id === escolhido.id)}
            />
          </div>
        ) : (
          <>
            <div className="flex min-h-12 items-center justify-between gap-2 pr-2 pl-5">
              {/* O nome do grupo recolhe a folha inteira: sobra só esta linha e o mapa. */}
              <button
                type="button"
                aria-expanded={!minimizada}
                onClick={() => {
                  setMinimizada(!minimizada);
                  setAberta(false);
                  setCriandoLugar(false);
                }}
                className="flex min-h-12 min-w-0 flex-1 items-center gap-2 text-left active:opacity-70"
              >
                <span className="min-w-0 truncate font-semibold text-body text-ink">
                  {grupo?.nome ?? 'Grupo'}
                </span>
                {minimizada ? (
                  <ChevronUp size={18} aria-hidden="true" className="shrink-0 text-ink-soft" />
                ) : (
                  <ChevronDown size={18} aria-hidden="true" className="shrink-0 text-ink-soft" />
                )}
                <span className="sr-only">{minimizada ? 'Mostrar aparelhos' : 'Minimizar'}</span>
              </button>
              {!minimizada && (
                <button
                  type="button"
                  onClick={() => {
                    setAberta(!aberta);
                    setCriandoLugar(false);
                  }}
                  className="min-h-12 shrink-0 px-3 text-caption text-ink-soft active:opacity-70"
                >
                  {aberta ? 'Fechar lista' : 'Ver lista'}
                </button>
              )}
            </div>

            {minimizada ? null : aberta ? (
              <>
                <nav className="flex gap-1 overflow-x-auto px-2">
                  {abas.map(({ aba: qual, rotulo }) => (
                    <button
                      key={qual}
                      type="button"
                      aria-pressed={aba === qual}
                      onClick={() => {
                        setAba(qual);
                        setCriandoLugar(false);
                      }}
                      className="min-h-12 shrink-0 border-transparent border-b-2 px-3 text-body text-ink-faint active:opacity-70 aria-pressed:border-ink aria-pressed:text-ink"
                    >
                      {rotulo}
                    </button>
                  ))}
                </nav>

                <div className="min-h-0 flex-1 overflow-y-auto px-5 pt-1">
                  {aba === 'lugares' && (
                    <FolhaDeLugares
                      lugares={lugares}
                      criando={criandoLugar}
                      aoMudarCriando={setCriandoLugar}
                      aoMudar={atualizar}
                    />
                  )}

                  {aba === 'aparelhos' && (
                    <ul className="divide-y divide-hairline">
                      {aparelhos.map((aparelho) => (
                        <li key={aparelho.id}>
                          <button
                            type="button"
                            onClick={() => escolher(aparelho)}
                            className="flex min-h-16 w-full items-center gap-3 py-2 text-left active:opacity-70"
                          >
                            <Avatar
                              aparelhoId={aparelho.id}
                              nome={aparelho.nome}
                              fotoHash={aparelho.foto_hash}
                            />
                            <span className="min-w-0 flex-1">
                              <span className="block truncate text-body text-ink">
                                {aparelho.nome}
                                {aparelho.este && <span className="text-ink-faint"> · você</span>}
                              </span>
                              {/* Duas linhas: com a fonte do sistema aumentada o estado não cabe em uma. */}
                              <span className="line-clamp-2 text-caption text-ink-soft tabular-nums">
                                {descrever(aparelho.estado, agora, aparelho.pausado)}
                              </span>
                            </span>
                            {aparelho.estado?.bateria != null && (
                              <span className="shrink-0 text-caption text-ink-soft tabular-nums">
                                {aparelho.estado.bateria}%
                              </span>
                            )}
                          </button>
                        </li>
                      ))}
                    </ul>
                  )}
                </div>
              </>
            ) : (
              // Recolhida: um rosto por aparelho, com o essencial embaixo. Tocar aproxima o mapa dele.
              <ul className="flex gap-1 overflow-x-auto px-3 pb-3">
                {aparelhos.map((aparelho) => (
                  <li key={aparelho.id} className="shrink-0">
                    <button
                      type="button"
                      onClick={() => escolher(aparelho)}
                      className="flex w-[5.5rem] flex-col items-center gap-1 rounded-xl px-1 py-2 active:bg-surface"
                    >
                      <Avatar
                        aparelhoId={aparelho.id}
                        nome={aparelho.nome}
                        fotoHash={aparelho.foto_hash}
                        tamanho={52}
                      />
                      <span className="w-full truncate text-center text-caption text-ink">
                        {aparelho.nome}
                      </span>
                      <span className="w-full truncate text-center text-caption text-ink-faint tabular-nums">
                        {situacao(aparelho.estado, agora, aparelho.pausado).titulo}
                      </span>
                    </button>
                  </li>
                ))}
                {!grupo && (
                  <li className="px-2 py-3 text-body text-ink-soft">
                    Buscando os aparelhos do grupo.
                  </li>
                )}
              </ul>
            )}
          </>
        )}
      </section>

      {menu && (
        <Gaveta
          nomeDoGrupo={grupo?.nome ?? 'Grupo'}
          este={aparelhos.find((aparelho) => aparelho.este)}
          aoEscolher={irPara}
          aoFechar={() => setMenu(false)}
        />
      )}
    </main>
  );
}

function BotaoDeControle({
  rotulo,
  aoTocar,
  children,
}: {
  rotulo: string;
  aoTocar: () => void;
  children: ReactNode;
}) {
  return (
    <button
      type="button"
      aria-label={rotulo}
      onClick={aoTocar}
      className="flex size-12 items-center justify-center border-hairline border-b text-ink last:border-b-0 active:bg-surface"
    >
      {children}
    </button>
  );
}

function BotaoDoMapa({
  rotulo,
  aoTocar,
  children,
}: {
  rotulo: string;
  aoTocar: () => void;
  children: ReactNode;
}) {
  return (
    <button
      type="button"
      aria-label={rotulo}
      onClick={aoTocar}
      className="pointer-events-auto flex size-12 items-center justify-center rounded-full border border-hairline bg-bg text-ink shadow-lg active:opacity-70"
    >
      {children}
    </button>
  );
}
