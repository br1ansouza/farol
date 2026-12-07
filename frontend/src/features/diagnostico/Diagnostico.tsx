import { type FormEvent, type ReactNode, useCallback, useEffect, useState } from 'react';

import { Botao } from '@/components/Botao';
import {
  type Coleta,
  type Diagnostico as Dados,
  type Estado,
  type EventoSimulado,
  localizacao,
  temLocalizacaoNativa,
} from '@/lib/localizacao';

const INTERVALO_MS = 5000;

const nomeDoEstado: Record<Estado, string> = {
  parado: 'Parado',
  andando: 'Andando',
  em_veiculo: 'Em veículo',
};

const nomeDaColeta: Record<Coleta, string> = {
  batimento: 'GPS desligado',
  balanceada: 'Precisão balanceada',
  alta_precisao: 'GPS de alta precisão',
};

const nomeDoContador: Record<string, string> = {
  gps_ligado: 'Vezes que o GPS ligou',
  cercas_armadas: 'Cercas armadas',
  posicoes_gravadas: 'Posições gravadas',
  posicoes_enviadas: 'Posições enviadas',
  falhas_de_envio: 'Falhas de envio',
  falhas_ao_armar: 'Falhas ao armar',
};

const eventos: { evento: EventoSimulado; rotulo: string }[] = [
  { evento: 'em_veiculo', rotulo: 'Entrou em veículo' },
  { evento: 'a_pe', rotulo: 'Começou a andar' },
  { evento: 'saiu_da_cerca', rotulo: 'Saiu da cerca' },
  { evento: 'parado', rotulo: 'Ficou parado' },
];

const hora = new Intl.DateTimeFormat('pt-BR', {
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
});

function mensagemDe(erro: unknown) {
  return erro instanceof Error ? erro.message : 'Não foi possível concluir.';
}

export function Diagnostico({ aoVoltar }: { aoVoltar: () => void }) {
  const [dados, setDados] = useState<Dados | null>(null);
  const [erro, setErro] = useState<string | null>(null);

  const atualizar = useCallback(async () => {
    try {
      setDados(await localizacao.diagnostico());
    } catch (falha) {
      setErro(mensagemDe(falha));
    }
  }, []);

  const executar = useCallback(
    async (acao: () => Promise<unknown>) => {
      setErro(null);
      try {
        await acao();
      } catch (falha) {
        setErro(mensagemDe(falha));
      }
      await atualizar();
    },
    [atualizar],
  );

  // Atualiza só com a tela visível: em segundo plano nenhum temporizador roda.
  useEffect(() => {
    if (!temLocalizacaoNativa) return;

    let temporizador: number | undefined;
    const ligar = () => {
      void atualizar();
      temporizador = window.setInterval(() => void atualizar(), INTERVALO_MS);
    };
    const desligar = () => window.clearInterval(temporizador);
    const aoMudarVisibilidade = () => {
      desligar();
      if (document.visibilityState === 'visible') ligar();
    };

    aoMudarVisibilidade();
    document.addEventListener('visibilitychange', aoMudarVisibilidade);
    return () => {
      desligar();
      document.removeEventListener('visibilitychange', aoMudarVisibilidade);
    };
  }, [atualizar]);

  return (
    <main className="flex min-h-dvh flex-col gap-6 px-5 pt-[calc(env(safe-area-inset-top)+12px)] pb-[calc(env(safe-area-inset-bottom)+24px)]">
      <header className="flex items-center gap-2">
        <button
          type="button"
          onClick={aoVoltar}
          className="-ml-3 min-h-12 px-3 text-body text-ink-soft active:opacity-70"
        >
          Voltar
        </button>
        <h1 className="font-semibold text-ink text-title">Diagnóstico</h1>
      </header>

      {erro && (
        <p role="alert" className="rounded-lg border border-hairline px-4 py-3 text-body text-ink">
          {erro}
        </p>
      )}

      {!temLocalizacaoNativa && (
        <p className="text-body text-ink-soft">
          A localização roda só no aparelho. No navegador não há o que mostrar.
        </p>
      )}

      {dados && (
        <>
          <Secao titulo="Agora">
            <Linha rotulo="Compartilhamento" valor={dados.ativo ? 'Ligado' : 'Desligado'} />
            <Linha rotulo="Estado" valor={nomeDoEstado[dados.estado]} />
            <Linha
              rotulo="Coleta"
              valor={dados.economia ? 'Mínima, bateria baixa' : nomeDaColeta[dados.coleta]}
            />
            <Linha rotulo="Cerca" valor={dados.cercaArmada ? 'Armada' : 'Sem cerca'} />
            <Linha
              rotulo="Bateria"
              valor={dados.bateria === null ? 'Sem leitura' : `${dados.bateria}%`}
            />
            <Linha rotulo="Fila para enviar" valor={String(dados.fila)} />
            <div className="pt-3">
              {dados.ativo ? (
                <Botao className="w-full" onClick={() => executar(() => localizacao.desativar())}>
                  Desligar compartilhamento
                </Botao>
              ) : (
                <Botao
                  variante="principal"
                  className="w-full"
                  onClick={() => executar(() => localizacao.ativar())}
                >
                  Ligar compartilhamento
                </Botao>
              )}
            </div>
          </Secao>

          <Secao titulo="Permissões">
            <LinhaDePermissao
              rotulo="Localização"
              concedida={dados.permissoes.localizacao}
              aoPedir={() => executar(() => localizacao.pedirPermissao({ qual: 'localizacao' }))}
            />
            <LinhaDePermissao
              rotulo="Localização o tempo todo"
              concedida={dados.permissoes.segundoPlano}
              aoPedir={() => executar(() => localizacao.pedirPermissao({ qual: 'segundoPlano' }))}
            />
            <LinhaDePermissao
              rotulo="Atividade física"
              concedida={dados.permissoes.atividade}
              aoPedir={() => executar(() => localizacao.pedirPermissao({ qual: 'atividade' }))}
            />
            <LinhaDePermissao
              rotulo="Notificações"
              concedida={dados.permissoes.notificacoes === 'granted'}
              aoPedir={() => executar(() => localizacao.pedirPermissao({ qual: 'notificacoes' }))}
            />
            <LinhaDePermissao
              rotulo="Sem economia de bateria"
              concedida={dados.permissoes.isentoDeBateria}
              aoPedir={() => executar(() => localizacao.pedirIsencaoDeBateria())}
            />
          </Secao>

          <Servidor
            configurado={dados.configurado}
            aoSalvar={(opcoes) => executar(() => localizacao.configurar(opcoes))}
          />

          <Secao titulo="Contadores">
            {Object.entries(dados.contadores).map(([chave, valor]) => (
              <Linha key={chave} rotulo={nomeDoContador[chave] ?? chave} valor={String(valor)} />
            ))}
          </Secao>

          <Secao titulo="Últimas posições na fila">
            {dados.ultimas.length === 0 ? (
              <p className="py-3 text-body text-ink-soft">Nenhuma posição esperando envio.</p>
            ) : (
              dados.ultimas.map((posicao) => (
                <Linha
                  key={posicao.emMs}
                  rotulo={`${hora.format(posicao.emMs)} · ${nomeDoEstado[posicao.estado]}`}
                  valor={[
                    `±${Math.round(posicao.precisaoM)} m`,
                    posicao.velocidadeMs === null
                      ? null
                      : `${Math.round(posicao.velocidadeMs * 3.6)} km/h`,
                  ]
                    .filter(Boolean)
                    .join(' · ')}
                />
              ))
            )}
          </Secao>

          {dados.depuravel && (
            <Secao titulo="Simular">
              <div className="grid grid-cols-2 gap-2 pt-3">
                {eventos.map(({ evento, rotulo }) => (
                  <Botao
                    key={evento}
                    onClick={() => executar(() => localizacao.simular({ evento }))}
                  >
                    {rotulo}
                  </Botao>
                ))}
              </div>
            </Secao>
          )}
        </>
      )}
    </main>
  );
}

function Secao({ titulo, children }: { titulo: string; children: ReactNode }) {
  return (
    <section>
      <h2 className="pb-1 text-caption text-ink-faint uppercase tracking-wide">{titulo}</h2>
      <div className="divide-y divide-hairline border-hairline border-t">{children}</div>
    </section>
  );
}

function Linha({ rotulo, valor }: { rotulo: string; valor: string }) {
  return (
    <div className="flex min-h-12 items-center justify-between gap-4 py-2">
      <span className="text-body text-ink-soft">{rotulo}</span>
      <span className="text-right text-body text-ink tabular-nums">{valor}</span>
    </div>
  );
}

function LinhaDePermissao({
  rotulo,
  concedida,
  aoPedir,
}: {
  rotulo: string;
  concedida: boolean;
  aoPedir: () => void;
}) {
  return (
    <div className="flex min-h-14 items-center justify-between gap-4 py-1">
      <span className="text-body text-ink-soft">{rotulo}</span>
      {concedida ? (
        <span className="text-body text-ink">Permitida</span>
      ) : (
        <Botao onClick={aoPedir}>Permitir</Botao>
      )}
    </div>
  );
}

function Servidor({
  configurado,
  aoSalvar,
}: {
  configurado: boolean;
  aoSalvar: (opcoes: { urlDoServidor: string; token: string }) => void;
}) {
  const [urlDoServidor, setUrlDoServidor] = useState('');
  const [token, setToken] = useState('');

  const enviar = (evento: FormEvent) => {
    evento.preventDefault();
    aoSalvar({ urlDoServidor: urlDoServidor.trim(), token: token.trim() });
    setToken('');
  };

  const campo =
    'min-h-12 w-full rounded-lg border border-hairline bg-surface px-3 text-body text-ink placeholder:text-ink-faint';

  return (
    <Secao titulo="Servidor">
      <Linha rotulo="Configuração" valor={configurado ? 'Salva no aparelho' : 'Não configurado'} />
      <form onSubmit={enviar} className="flex flex-col gap-2 pt-3">
        <label className="flex flex-col gap-1 text-caption text-ink-soft">
          Endereço
          <input
            className={campo}
            type="url"
            inputMode="url"
            autoComplete="off"
            placeholder="https://"
            value={urlDoServidor}
            onChange={(e) => setUrlDoServidor(e.target.value)}
            required
          />
        </label>
        <label className="flex flex-col gap-1 text-caption text-ink-soft">
          Token de desenvolvimento
          <input
            className={campo}
            type="password"
            autoComplete="off"
            value={token}
            onChange={(e) => setToken(e.target.value)}
            required
          />
        </label>
        <Botao type="submit">Salvar</Botao>
      </form>
    </Secao>
  );
}
