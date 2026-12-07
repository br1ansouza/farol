import {
  Activity,
  BatteryCharging,
  Bell,
  Check,
  Hourglass,
  type LucideIcon,
  MapPin,
  MapPinned,
} from 'lucide-react';
import { useCallback, useEffect, useState } from 'react';

import { useAvisar } from '@/components/Avisos';
import { Botao } from '@/components/Botao';
import { Aviso, Tela } from '@/components/Tela';
import { mensagemDe } from '@/lib/acesso';
import { informarCompartilhamento } from '@/lib/grupo';
import { type Diagnostico, localizacao } from '@/lib/localizacao';

interface Props {
  aoConcluir: () => void;
}

interface Passo {
  chave: 'localizacao' | 'segundoPlano' | 'atividade' | 'notificacoes' | 'bateria' | 'desuso';
  titulo: string;
  porque: string;
  icone: LucideIcon;
  obrigatorio: boolean;
  concedida: (dados: Diagnostico) => boolean;
}

const passos: Passo[] = [
  {
    chave: 'localizacao',
    titulo: 'Localização',
    porque: 'Para o grupo ver onde este aparelho está.',
    icone: MapPin,
    obrigatorio: true,
    concedida: (d) => d.permissoes.localizacao,
  },
  {
    chave: 'segundoPlano',
    titulo: 'Localização o tempo todo',
    porque:
      'Para funcionar com a tela bloqueada e o app fechado. Na tela do Android, escolha "Permitir o tempo todo".',
    icone: MapPinned,
    obrigatorio: true,
    concedida: (d) => d.permissoes.segundoPlano,
  },
  {
    chave: 'atividade',
    titulo: 'Atividade física',
    porque:
      'Para perceber quando você entra em um veículo e ligar o GPS só nessa hora. É o que poupa bateria.',
    icone: Activity,
    obrigatorio: true,
    concedida: (d) => d.permissoes.atividade,
  },
  {
    chave: 'notificacoes',
    titulo: 'Notificações',
    porque:
      'Para receber recados do grupo. Durante um percurso aparece um aviso discreto, que o Android exige.',
    icone: Bell,
    obrigatorio: false,
    concedida: (d) => d.permissoes.notificacoes === 'granted',
  },
  {
    chave: 'bateria',
    titulo: 'Bateria sem restrição',
    porque:
      'Para o Android não encerrar o Farol em segundo plano e os recados chegarem na hora com a tela bloqueada.',
    icone: BatteryCharging,
    obrigatorio: false,
    concedida: (d) => d.permissoes.isentoDeBateria,
  },
  {
    chave: 'desuso',
    titulo: 'Não pausar se ficar sem uso',
    porque:
      'Quem fica meses sem abrir um app tem as permissões retiradas pelo Android, e o Farol pararia de mostrar onde este aparelho está. Na tela do Android, desligue "Pausar atividade do app se não for usado".',
    icone: Hourglass,
    obrigatorio: false,
    concedida: (d) => d.permissoes.livreDePausaPorDesuso,
  },
];

/** Pede uma permissão de cada vez, dizendo para que serve, antes de ligar o compartilhamento. */
export function Permissoes({ aoConcluir }: Props) {
  const [dados, setDados] = useState<Diagnostico | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const avisar = useAvisar();

  const atualizar = useCallback(async () => setDados(await localizacao.diagnostico()), []);

  // Algumas permissões são dadas na tela de ajustes do Android: ao voltar, confere de novo.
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
    } catch (falha) {
      setErro(mensagemDe(falha));
    } finally {
      await atualizar();
      setOcupado(false);
    }
  };

  const pedir = (passo: Passo) =>
    executar(() =>
      passo.chave === 'bateria'
        ? localizacao.pedirIsencaoDeBateria()
        : passo.chave === 'desuso'
          ? localizacao.pedirSemPausaPorDesuso()
          : localizacao.pedirPermissao({ qual: passo.chave }),
    );

  const comecar = () =>
    executar(async () => {
      await localizacao.ativar();
      await informarCompartilhamento(true);
      avisar('Compartilhando a localização');
      aoConcluir();
    });

  const pronto =
    dados !== null && passos.every((passo) => !passo.obrigatorio || passo.concedida(dados));
  // Só o primeiro passo pendente fica em destaque: uma decisão de cada vez.
  const proximo = dados ? passos.find((passo) => !passo.concedida(dados)) : undefined;

  return (
    <Tela titulo="Compartilhar a localização">
      <p className="text-body text-ink-soft">
        O Farol precisa de algumas permissões para mostrar ao grupo onde este aparelho está, mesmo
        com a tela bloqueada. O GPS só liga durante um percurso.
      </p>

      {erro && <Aviso>{erro}</Aviso>}

      {dados && (
        <ol className="flex flex-col gap-3">
          {passos.map((passo) => {
            const concedida = passo.concedida(dados);
            const Icone = passo.icone;
            return (
              <li
                key={passo.chave}
                className={`flex flex-col gap-3 rounded-2xl border bg-surface p-4 ${passo === proximo ? 'border-ink' : 'border-hairline'}`}
              >
                <div className="flex items-start gap-3">
                  <Icone size={22} aria-hidden="true" className="mt-0.5 shrink-0 text-ink-soft" />
                  <div className="min-w-0 flex-1">
                    <p className="font-medium text-body text-ink">
                      {passo.titulo}
                      {!passo.obrigatorio && (
                        <span className="font-normal text-ink-faint"> · opcional</span>
                      )}
                    </p>
                    <p className="text-caption text-ink-soft">{passo.porque}</p>
                  </div>
                  {concedida && (
                    <span className="flex shrink-0 items-center gap-1 text-caption text-ink">
                      <Check size={18} aria-hidden="true" />
                      Permitida
                    </span>
                  )}
                </div>
                {!concedida && (
                  <Botao
                    variante={passo === proximo ? 'principal' : 'secundario'}
                    disabled={ocupado}
                    onClick={() => pedir(passo)}
                  >
                    Permitir
                  </Botao>
                )}
              </li>
            );
          })}
        </ol>
      )}

      <div className="mt-auto flex flex-col gap-2 pt-2">
        <Botao variante="principal" disabled={!pronto || ocupado} onClick={comecar}>
          Começar a compartilhar
        </Botao>
        <button
          type="button"
          onClick={aoConcluir}
          className="min-h-12 text-body text-ink-soft active:opacity-70"
        >
          Agora não
        </button>
      </div>
    </Tela>
  );
}
