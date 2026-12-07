import { type FormEvent, useState } from 'react';

import { useAvisar } from '@/components/Avisos';
import { Botao } from '@/components/Botao';
import { Campo } from '@/components/Campo';
import { mensagemDe } from '@/lib/acesso';
import { criarLugar, type Lugar, removerLugar } from '@/lib/grupo';
import { mapa } from '@/lib/mapa';

interface Props {
  lugares: Lugar[];
  criando: boolean;
  aoMudarCriando: (criando: boolean) => void;
  aoMudar: () => Promise<void>;
}

const RAIOS = [100, 150, 300, 500];

/** Conteúdo da folha quando o assunto é lugares: lista, ou o formulário de um lugar novo. */
export function FolhaDeLugares({ lugares, criando, aoMudarCriando, aoMudar }: Props) {
  const [nome, setNome] = useState('');
  const [raio, setRaio] = useState(150);
  const [confirmando, setConfirmando] = useState<string | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const avisar = useAvisar();

  const executar = async (acao: () => Promise<unknown>) => {
    setErro(null);
    setOcupado(true);
    try {
      await acao();
      await aoMudar();
    } catch (falha) {
      setErro(mensagemDe(falha));
    } finally {
      setOcupado(false);
      setConfirmando(null);
    }
  };

  const salvar = (evento: FormEvent) => {
    evento.preventDefault();
    void executar(async () => {
      // O lugar fica onde a mira do mapa está apontando.
      const { lat, lon } = mapa.centro();
      await criarLugar({ nome: nome.trim(), lat, lon, raio_m: raio });
      avisar(`${nome.trim()} criado`);
      setNome('');
      aoMudarCriando(false);
    });
  };

  if (criando) {
    return (
      <form onSubmit={salvar} className="flex flex-col gap-3 pb-4">
        <p className="text-caption text-ink-soft">
          Arraste o mapa até a mira ficar em cima do lugar.
        </p>
        <Campo
          rotulo="Nome"
          value={nome}
          onChange={(e) => setNome(e.target.value)}
          autoCapitalize="sentences"
          maxLength={80}
          placeholder="Casa"
          required
        />
        <fieldset className="flex flex-col gap-1.5">
          <legend className="pb-1.5 text-caption text-ink-soft">Raio</legend>
          <div className="grid grid-cols-4 gap-2">
            {RAIOS.map((opcao) => (
              <Botao
                key={opcao}
                variante={opcao === raio ? 'principal' : 'secundario'}
                aria-pressed={opcao === raio}
                className="whitespace-nowrap px-0"
                onClick={() => setRaio(opcao)}
              >
                {opcao} m
              </Botao>
            ))}
          </div>
        </fieldset>
        {erro && <p className="text-body text-ink">{erro}</p>}
        <div className="grid grid-cols-2 gap-2">
          <Botao disabled={ocupado} onClick={() => aoMudarCriando(false)}>
            Cancelar
          </Botao>
          <Botao type="submit" variante="principal" disabled={ocupado}>
            Salvar
          </Botao>
        </div>
      </form>
    );
  }

  return (
    <div className="flex flex-col gap-3 pb-4">
      {erro && <p className="text-body text-ink">{erro}</p>}

      {lugares.length === 0 ? (
        <p className="py-3 text-body text-ink-soft">
          Nenhum lugar ainda. Com um lugar criado, o estado passa a dizer "Parado em Casa".
        </p>
      ) : (
        <ul className="divide-y divide-hairline border-hairline border-t">
          {lugares.map((lugar) => (
            <li key={lugar.id} className="flex min-h-16 items-center gap-3 py-2">
              <button
                type="button"
                onClick={() => mapa.focar({ lat: lugar.lat, lon: lugar.lon })}
                className="min-h-12 min-w-0 flex-1 text-left active:opacity-70"
              >
                <span className="block truncate text-body text-ink">{lugar.nome}</span>
                <span className="block text-caption text-ink-soft tabular-nums">
                  Raio de {lugar.raio_m} m
                </span>
              </button>
              {confirmando === lugar.id ? (
                <Botao
                  variante="principal"
                  disabled={ocupado}
                  onClick={() =>
                    executar(async () => {
                      await removerLugar(lugar.id);
                      avisar(`${lugar.nome} removido`);
                    })
                  }
                >
                  Confirmar
                </Botao>
              ) : (
                <Botao disabled={ocupado} onClick={() => setConfirmando(lugar.id)}>
                  Remover
                </Botao>
              )}
            </li>
          ))}
        </ul>
      )}

      <Botao variante="principal" onClick={() => aoMudarCriando(true)}>
        Novo lugar
      </Botao>
    </div>
  );
}
