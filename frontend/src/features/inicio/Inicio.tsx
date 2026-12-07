import { useCallback, useEffect, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { useAvisar } from '@/components/Avisos';
import { Botao } from '@/components/Botao';
import { Marca } from '@/components/Marca';
import { Aviso, Secao } from '@/components/Tela';
import { Atualizacao } from '@/features/atualizacao/Atualizacao';
import { Perfil } from '@/features/perfil/Perfil';
import { acesso, ForaDoGrupo, mensagemDe } from '@/lib/acesso';
import {
  type Aparelho,
  buscarEventos,
  buscarGrupo,
  destrancar,
  type Evento,
  type Grupo,
  grupoEmCache,
  informarCompartilhamento,
  removerAparelho,
  trancar,
  trocarChave,
} from '@/lib/grupo';
import { type Diagnostico, localizacao, type Permissao } from '@/lib/localizacao';

interface Props {
  aoVoltar: () => void;
  aoSairDoGrupo: () => void;
  aoGerarConvite: (chave: string) => void;
  aoAbrirDiagnostico: () => void;
}

const dataHora = new Intl.DateTimeFormat('pt-BR', {
  day: '2-digit',
  month: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
});

const textoDoEvento: Record<string, (aparelho: string) => string> = {
  grupo_criado: (a) => `${a} criou o grupo`,
  aparelho_entrou: (a) => `${a} entrou no grupo`,
  aparelho_saiu: (a) => `${a} saiu do grupo`,
  aparelho_removido: (a) => `${a} foi removido`,
  grupo_trancado: (a) => `${a} trancou o grupo`,
  grupo_destrancado: (a) => `${a} destrancou o grupo`,
  chave_trocada: (a) => `${a} gerou um convite novo`,
};

const nomeDoEstado = { parado: 'Parado', andando: 'Andando', em_veiculo: 'Em veículo' } as const;

const permissoesNaOrdem: Permissao[] = ['localizacao', 'segundoPlano', 'atividade', 'notificacoes'];

export function Inicio({ aoVoltar, aoSairDoGrupo, aoGerarConvite, aoAbrirDiagnostico }: Props) {
  // Abre com o último estado conhecido e atualiza por trás.
  const [grupo, setGrupo] = useState<Grupo | null>(grupoEmCache);
  const [eventos, setEventos] = useState<Evento[]>([]);
  const [coleta, setColeta] = useState<Diagnostico | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const [confirmando, setConfirmando] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const [editandoPerfil, setEditandoPerfil] = useState(false);
  const avisar = useAvisar();

  const tratar = useCallback(
    (falha: unknown) => {
      if (falha instanceof ForaDoGrupo) aoSairDoGrupo();
      else setErro(mensagemDe(falha));
    },
    [aoSairDoGrupo],
  );

  const atualizar = useCallback(async () => {
    try {
      const [novoGrupo, novosEventos, novaColeta] = await Promise.all([
        buscarGrupo(),
        buscarEventos(),
        localizacao.diagnostico(),
      ]);
      setGrupo(novoGrupo);
      setEventos(novosEventos);
      setColeta(novaColeta);
      setErro(null);
    } catch (falha) {
      tratar(falha);
    }
  }, [tratar]);

  useEffect(() => {
    const aoVoltar = () => {
      if (document.visibilityState === 'visible') void atualizar();
    };
    aoVoltar();
    document.addEventListener('visibilitychange', aoVoltar);
    return () => document.removeEventListener('visibilitychange', aoVoltar);
  }, [atualizar]);

  const executar = async (acao: () => Promise<unknown>) => {
    setErro(null);
    setOcupado(true);
    try {
      await acao();
      await atualizar();
    } catch (falha) {
      tratar(falha);
    } finally {
      setOcupado(false);
      setConfirmando(null);
    }
  };

  const ligarCompartilhamento = () =>
    executar(async () => {
      for (const qual of permissoesNaOrdem) await localizacao.pedirPermissao({ qual });
      await localizacao.ativar();
      await informarCompartilhamento(true);
      avisar('Compartilhando a localização');
    });

  const sair = () =>
    executar(async () => {
      await acesso.sair();
      aoSairDoGrupo();
    });

  const este = grupo?.aparelhos.find((aparelho) => aparelho.este);
  if (editandoPerfil && este) {
    return <Perfil aparelho={este} aoVoltar={() => setEditandoPerfil(false)} aoMudar={atualizar} />;
  }

  return (
    <main className="flex min-h-dvh flex-col gap-6 px-5 pt-[calc(env(safe-area-inset-top)+20px)] pb-[calc(env(safe-area-inset-bottom)+12px)]">
      <header className="flex flex-col gap-3">
        <div className="flex items-center justify-between">
          <Marca />
          <button
            type="button"
            onClick={aoVoltar}
            className="-mr-3 min-h-12 px-3 text-body text-ink-soft active:opacity-70"
          >
            Mapa
          </button>
        </div>
        <h1 className="font-semibold text-ink text-title">{grupo?.nome ?? 'Grupo'}</h1>
      </header>

      {erro && <Aviso>{erro}</Aviso>}

      {coleta && (
        <Secao titulo="Minha localização">
          <div className="flex min-h-14 items-center justify-between gap-4 py-2">
            <span className="text-body text-ink">
              {coleta.ativo
                ? `Compartilhando · ${nomeDoEstado[coleta.estado]}`
                : 'Não estou compartilhando'}
            </span>
            {coleta.ativo ? (
              <Botao
                disabled={ocupado}
                onClick={() =>
                  executar(async () => {
                    await localizacao.desativar();
                    // O grupo vê "Pausado" em vez de achar que o aparelho está parado no último lugar.
                    await informarCompartilhamento(false);
                    avisar('Compartilhamento pausado');
                  })
                }
              >
                Pausar
              </Botao>
            ) : (
              <Botao variante="principal" disabled={ocupado} onClick={ligarCompartilhamento}>
                Compartilhar
              </Botao>
            )}
          </div>
          {!coleta.ativo && (
            <p className="py-3 text-caption text-ink-soft">
              Para funcionar com a tela bloqueada, o Farol precisa da localização o tempo todo e do
              reconhecimento de atividade física. Quando o Android perguntar, escolha "Permitir o
              tempo todo". O GPS só liga durante um percurso.
            </p>
          )}
        </Secao>
      )}

      <Secao titulo="Aparelhos">
        {grupo?.aparelhos.map((aparelho) => (
          <div key={aparelho.id} className="flex min-h-16 items-center gap-3 py-2">
            <Avatar aparelhoId={aparelho.id} nome={aparelho.nome} fotoHash={aparelho.foto_hash} />
            <div className="min-w-0 flex-1">
              <p className="truncate text-body text-ink">{aparelho.nome}</p>
              <p className="text-caption text-ink-faint">
                {aparelho.este
                  ? 'Este aparelho'
                  : `Entrou em ${dataHora.format(new Date(aparelho.entrou_em))}`}
              </p>
            </div>
            <AcaoDoAparelho
              aparelho={aparelho}
              confirmando={confirmando === aparelho.id}
              ocupado={ocupado}
              aoEditar={() => setEditandoPerfil(true)}
              aoPedirRemocao={() => setConfirmando(aparelho.id)}
              aoRemover={() => executar(() => removerAparelho(aparelho.id))}
            />
          </div>
        ))}
        {!grupo && <p className="py-3 text-body text-ink-soft">Buscando os aparelhos do grupo.</p>}
      </Secao>

      {grupo && (
        <Secao titulo="Convites">
          <p className="py-3 text-body text-ink-soft">
            {grupo.aceita_novos
              ? `Aceitando aparelhos novos até ${dataHora.format(new Date(grupo.tranca_sozinho_em))}.`
              : 'Trancado: ninguém novo entra, mesmo com a chave.'}
          </p>
          <div className="grid grid-cols-2 gap-2 py-3">
            <Botao
              disabled={ocupado}
              onClick={() => executar(async () => aoGerarConvite(await trocarChave()))}
            >
              Gerar convite
            </Botao>
            {grupo.aceita_novos ? (
              <Botao
                disabled={ocupado}
                onClick={() =>
                  executar(async () => {
                    await trancar();
                    avisar('Grupo trancado');
                  })
                }
              >
                Trancar
              </Botao>
            ) : (
              <Botao
                disabled={ocupado}
                onClick={() =>
                  executar(async () => {
                    await destrancar();
                    avisar('Grupo aceitando aparelhos por 24 horas');
                  })
                }
              >
                Destrancar
              </Botao>
            )}
          </div>
          <p className="py-3 text-caption text-ink-faint">
            Gerar um convite troca a chave do grupo: o convite anterior deixa de valer.
          </p>
        </Secao>
      )}

      <Secao titulo="Atividade">
        {eventos.length === 0 ? (
          <p className="py-3 text-body text-ink-soft">Nada por aqui ainda.</p>
        ) : (
          eventos.map((evento) => (
            <div key={evento.id} className="flex min-h-12 items-center justify-between gap-4 py-2">
              <span className="min-w-0 truncate text-body text-ink-soft">
                {(textoDoEvento[evento.tipo] ?? ((a) => `${a}: ${evento.tipo}`))(
                  evento.aparelho ?? 'Alguém',
                )}
              </span>
              <span className="shrink-0 text-caption text-ink-faint tabular-nums">
                {dataHora.format(new Date(evento.em))}
              </span>
            </div>
          ))
        )}
      </Secao>

      <Atualizacao />

      <footer className="mt-auto flex items-center justify-between pt-4">
        <button
          type="button"
          onClick={aoAbrirDiagnostico}
          className="-ml-3 min-h-12 px-3 text-body text-ink-soft active:opacity-70"
        >
          Diagnóstico
        </button>
        {confirmando === 'sair' ? (
          <Botao variante="principal" disabled={ocupado} onClick={sair}>
            Confirmar saída
          </Botao>
        ) : (
          <button
            type="button"
            onClick={() => setConfirmando('sair')}
            className="-mr-3 min-h-12 px-3 text-body text-ink-soft active:opacity-70"
          >
            Sair do grupo
          </button>
        )}
      </footer>
    </main>
  );
}

function AcaoDoAparelho({
  aparelho,
  confirmando,
  ocupado,
  aoEditar,
  aoPedirRemocao,
  aoRemover,
}: {
  aparelho: Aparelho;
  confirmando: boolean;
  ocupado: boolean;
  aoEditar: () => void;
  aoPedirRemocao: () => void;
  aoRemover: () => void;
}) {
  if (aparelho.este) return <Botao onClick={aoEditar}>Editar</Botao>;

  return confirmando ? (
    <Botao variante="principal" disabled={ocupado} onClick={aoRemover}>
      Confirmar
    </Botao>
  ) : (
    <Botao disabled={ocupado} onClick={aoPedirRemocao}>
      Remover
    </Botao>
  );
}
