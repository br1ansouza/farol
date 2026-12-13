import { useCallback, useEffect, useRef, useState } from 'react';

import { Tela as Moldura } from '@/components/Tela';
import { Atualizacao } from '@/features/atualizacao/Atualizacao';
import { Bloqueio } from '@/features/bloqueio/Bloqueio';
import { Diagnostico } from '@/features/diagnostico/Diagnostico';
import { ChaveDoGrupo } from '@/features/entrada/ChaveDoGrupo';
import { Entrada } from '@/features/entrada/Entrada';
import { Inicio } from '@/features/inicio/Inicio';
import { Mapa } from '@/features/mapa/Mapa';
import { TelaDePerfil } from '@/features/perfil/TelaDePerfil';
import { Permissoes } from '@/features/permissoes/Permissoes';
import { ResumoDaSemana } from '@/features/resumo/ResumoDaSemana';
import { acesso, type EstadoDoAcesso, noAparelho } from '@/lib/acesso';
import { limparCache } from '@/lib/grupo';

type Tela = 'mapa' | 'grupo' | 'diagnostico' | 'perfil' | 'permissoes' | 'atualizacao' | 'resumo';

// Voltar ao app depois deste tempo fora pede o desbloqueio de novo.
const TEMPO_PARA_BLOQUEAR_MS = 60_000;

export function App() {
  const [estado, setEstado] = useState<EstadoDoAcesso | null>(null);
  const [liberado, setLiberado] = useState(false);
  const [tela, setTela] = useState<Tela>('mapa');
  const [chaveNova, setChaveNova] = useState<string | null>(null);
  const saiuEm = useRef<number | null>(null);

  const carregar = useCallback(async () => {
    const novo = await acesso.estado();
    setEstado(novo);
    // Aberto por uma notificação: depois do desbloqueio, o app cai na tela pedida.
    if (novo.abrir) setTela(novo.abrir);
  }, []);

  useEffect(() => {
    if (!noAparelho) return;
    void carregar();

    const ouvinte = acesso.addListener('conviteAberto', ({ link }) =>
      setEstado((atual) => (atual && !atual.membro ? { ...atual, convite: link } : atual)),
    );
    // Notificação tocada com o app já aberto.
    const aoPedirTela = acesso.addListener('abrirTela', ({ tela: pedida }) => setTela(pedida));
    const aoMudarVisibilidade = () => {
      if (document.visibilityState === 'hidden') {
        saiuEm.current = Date.now();
      } else if (saiuEm.current && Date.now() - saiuEm.current > TEMPO_PARA_BLOQUEAR_MS) {
        setLiberado(false);
      }
    };
    document.addEventListener('visibilitychange', aoMudarVisibilidade);
    return () => {
      void ouvinte.then((o) => o.remove());
      void aoPedirTela.then((o) => o.remove());
      document.removeEventListener('visibilitychange', aoMudarVisibilidade);
    };
  }, [carregar]);

  const aoSairDoGrupo = useCallback(() => {
    limparCache();
    setTela('mapa');
    setChaveNova(null);
    void carregar();
  }, [carregar]);

  if (!noAparelho) {
    return (
      <main className="flex min-h-dvh flex-col justify-center gap-2 px-5">
        <h1 className="font-semibold text-ink text-title">Farol</h1>
        <p className="max-w-[32ch] text-body text-ink-soft">
          O Farol roda só como app Android. No navegador não há o que mostrar.
        </p>
      </main>
    );
  }

  // Enquanto o estado não chega, a tela fica no fundo do app: sem indicador de espera.
  if (!estado) return null;

  if (!estado.membro) {
    return (
      <Entrada
        key={estado.convite ?? 'sem-convite'}
        nomeSugerido={estado.nomeSugerido}
        convite={estado.convite}
        aoEntrar={({ chave }) => {
          // Quem acabou de criar o grupo ou digitar a chave já provou quem é.
          setLiberado(true);
          setChaveNova(chave);
          // Quem acabou de entrar ainda não compartilha nada: o próximo passo são as permissões.
          setTela('permissoes');
          void carregar();
        }}
      />
    );
  }

  if (!liberado) return <Bloqueio aoLiberar={() => setLiberado(true)} />;

  if (chaveNova && estado.servidor) {
    return <ChaveDoGrupo chave={chaveNova} aoConcluir={() => setChaveNova(null)} />;
  }

  if (tela === 'diagnostico') return <Diagnostico aoVoltar={() => setTela('mapa')} />;

  if (tela === 'atualizacao') {
    return (
      <Moldura titulo="Atualização" aoVoltar={() => setTela('mapa')}>
        <Atualizacao />
      </Moldura>
    );
  }

  if (tela === 'permissoes') return <Permissoes aoConcluir={() => setTela('mapa')} />;

  if (tela === 'resumo') return <ResumoDaSemana aoVoltar={() => setTela('mapa')} />;

  if (tela === 'perfil') {
    return <TelaDePerfil aoVoltar={() => setTela('mapa')} aoSairDoGrupo={aoSairDoGrupo} />;
  }

  if (tela === 'mapa' && estado.servidor) {
    return (
      <Mapa
        servidor={estado.servidor}
        aoSairDoGrupo={aoSairDoGrupo}
        aoAbrirGrupo={() => setTela('grupo')}
        aoAbrirDiagnostico={() => setTela('diagnostico')}
        aoAbrirPerfil={() => setTela('perfil')}
        aoPedirPermissoes={() => setTela('permissoes')}
        aoAbrirAtualizacao={() => setTela('atualizacao')}
        aoAbrirResumo={() => setTela('resumo')}
      />
    );
  }

  return (
    <Inicio
      aoVoltar={() => setTela('mapa')}
      aoSairDoGrupo={aoSairDoGrupo}
      aoGerarConvite={setChaveNova}
      aoAbrirDiagnostico={() => setTela('diagnostico')}
    />
  );
}
