import { ChevronRight, Plus } from 'lucide-react';
import { type FormEvent, useState } from 'react';

import { useAvisar } from '@/components/Avisos';
import { Botao } from '@/components/Botao';
import { Campo } from '@/components/Campo';
import { mensagemDe } from '@/lib/acesso';
import { atualizarLugar, criarLugar, type Lugar, removerLugar } from '@/lib/grupo';
import { mapa } from '@/lib/mapa';

interface Props {
  lugares: Lugar[];
  /** Verdadeiro enquanto o formulário está aberto: a tela do mapa mostra a mira. */
  criando: boolean;
  aoMudarCriando: (criando: boolean) => void;
  aoMudar: () => Promise<void>;
}

// Um lugar é uma casa ou um prédio e o entorno imediato, não o bairro.
const RAIOS = [20, 30, 40];
const RAIO_PADRAO = 40;
const ZOOM_NO_LUGAR = 18;

/** Conteúdo da folha quando o assunto é lugares: a lista, ou o formulário de um lugar novo ou existente. */
export function FolhaDeLugares({ lugares, criando, aoMudarCriando, aoMudar }: Props) {
  const [editando, setEditando] = useState<Lugar | null>(null);
  const [nome, setNome] = useState('');
  const [raio, setRaio] = useState(RAIO_PADRAO);
  const [confirmandoRemocao, setConfirmandoRemocao] = useState(false);
  const [erro, setErro] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const avisar = useAvisar();

  const abrir = (lugar: Lugar | null) => {
    setEditando(lugar);
    setNome(lugar?.nome ?? '');
    setRaio(lugar?.raio_m ?? RAIO_PADRAO);
    setConfirmandoRemocao(false);
    setErro(null);
    // Editar leva a mira para onde o lugar está; quem quiser só trocar o nome não mexe no mapa.
    if (lugar) mapa.focar({ lat: lugar.lat, lon: lugar.lon, zoom: ZOOM_NO_LUGAR });
    aoMudarCriando(true);
  };

  const fechar = () => {
    setEditando(null);
    setConfirmandoRemocao(false);
    aoMudarCriando(false);
  };

  const executar = async (acao: () => Promise<string>) => {
    setErro(null);
    setOcupado(true);
    try {
      const aviso = await acao();
      await aoMudar();
      avisar(aviso);
      fechar();
    } catch (falha) {
      setErro(mensagemDe(falha));
    } finally {
      setOcupado(false);
    }
  };

  const salvar = (evento: FormEvent) => {
    evento.preventDefault();
    void executar(async () => {
      // O lugar fica onde a mira do mapa está apontando.
      const { lat, lon } = mapa.centro();
      const dados = { nome: nome.trim(), lat, lon, raio_m: raio };
      if (editando) {
        await atualizarLugar(editando.id, dados);
        return `${dados.nome} atualizado`;
      }
      await criarLugar(dados);
      return `${dados.nome} criado`;
    });
  };

  const remover = (lugar: Lugar) =>
    executar(async () => {
      await removerLugar(lugar.id);
      return `${lugar.nome} removido`;
    });

  if (criando) {
    return (
      <form onSubmit={salvar} className="flex flex-col gap-3 pb-4">
        <p className="text-caption text-ink-soft">
          {editando
            ? 'Para mudar de posição, arraste o mapa até a mira ficar no lugar certo.'
            : 'Arraste o mapa até a mira ficar em cima do lugar.'}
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
          <div className="grid grid-cols-3 gap-2">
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
        {erro && (
          <p role="alert" className="text-body text-ink">
            {erro}
          </p>
        )}
        <div className="grid grid-cols-2 gap-2">
          <Botao disabled={ocupado} onClick={fechar}>
            Cancelar
          </Botao>
          <Botao type="submit" variante="principal" disabled={ocupado}>
            {ocupado ? 'Salvando' : 'Salvar'}
          </Botao>
        </div>
        {editando &&
          (confirmandoRemocao ? (
            <Botao disabled={ocupado} onClick={() => remover(editando)}>
              Confirmar: remover {editando.nome}
            </Botao>
          ) : (
            <button
              type="button"
              onClick={() => setConfirmandoRemocao(true)}
              className="min-h-12 text-body text-ink-soft active:opacity-70"
            >
              Remover este lugar
            </button>
          ))}
      </form>
    );
  }

  return (
    <div className="flex flex-col gap-3 pb-4">
      {lugares.length === 0 ? (
        <p className="py-3 text-body text-ink-soft">
          Nenhum lugar ainda. Com um lugar criado, o estado passa a dizer "Em Casa há 2 h".
        </p>
      ) : (
        <ul className="divide-y divide-hairline">
          {lugares.map((lugar) => (
            <li key={lugar.id}>
              <button
                type="button"
                onClick={() => abrir(lugar)}
                className="flex min-h-16 w-full items-center gap-3 py-2 text-left active:opacity-70"
              >
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-body text-ink">{lugar.nome}</span>
                  <span className="block text-caption text-ink-soft tabular-nums">
                    Raio de {lugar.raio_m} m
                  </span>
                </span>
                <ChevronRight size={20} aria-hidden="true" className="shrink-0 text-ink-faint" />
              </button>
            </li>
          ))}
        </ul>
      )}

      <Botao
        variante="principal"
        className="flex items-center justify-center gap-2"
        onClick={() => abrir(null)}
      >
        <Plus size={20} aria-hidden="true" />
        Novo lugar
      </Botao>
    </div>
  );
}
