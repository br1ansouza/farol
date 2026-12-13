import { Capacitor, registerPlugin } from '@capacitor/core';

export type Estado = 'parado' | 'andando' | 'em_veiculo';
export type Coleta = 'batimento' | 'balanceada' | 'alta_precisao';
export type Permissao = 'localizacao' | 'segundoPlano' | 'atividade' | 'notificacoes';
export type EventoSimulado = 'em_veiculo' | 'a_pe' | 'parado' | 'saiu_da_cerca' | 'relogio';

export interface Permissoes {
  localizacao: boolean;
  segundoPlano: boolean;
  atividade: boolean;
  notificacoes: 'granted' | 'denied' | 'prompt' | 'prompt-with-rationale';
  isentoDeBateria: boolean;
  /** O Android não vai tirar as permissões nem parar o app por falta de uso. */
  livreDePausaPorDesuso: boolean;
}

export interface PosicaoRecente {
  emMs: number;
  precisaoM: number;
  velocidadeMs: number | null;
  estado: Estado;
}

/** Como o Android classifica o uso do app: quanto menos usado, mais ele segura trabalho em segundo plano. */
export type UsoDoApp = 'ativo' | 'regular' | 'frequente' | 'raro' | 'restrito' | 'isento';

/** O que o próprio Android pode estar fazendo contra a coleta. O app só consegue mostrar. */
export interface SituacaoDoAndroid {
  economiaDeBateria: boolean;
  /** Com a economia de bateria ligada, este aparelho corta a localização quando a tela apaga. */
  localizacaoParaComTelaApagada: boolean;
  localizacaoLigada: boolean;
  /** Nulo em Android anterior ao 9, que não tem essa classificação. */
  usoDoApp: UsoDoApp | null;
}

export interface Diagnostico {
  ativo: boolean;
  membro: boolean;
  estado: Estado;
  coleta: Coleta;
  economia: boolean;
  /** GPS ligado por poucos minutos depois de sair de um lugar, para ver se é veículo. */
  sondando: boolean;
  /** O serviço de percurso está de pé. Falso com GPS ligado quer dizer que o Android o recusou. */
  servicoDePe: boolean;
  cercaArmada: boolean;
  android: SituacaoDoAndroid;
  fila: number;
  bateria: number | null;
  contadores: Record<string, number>;
  ultimas: PosicaoRecente[];
  permissoes: Permissoes;
  recados: SituacaoDosRecados;
  depuravel: boolean;
}

/** Por onde o recado passa até virar notificação: serve para achar onde ele para. */
export interface SituacaoDosRecados {
  /** O serviço que escuta o servidor está de pé. */
  escutando: boolean;
  /** A conexão com o servidor está aberta agora. */
  conectado: boolean;
  /** O Android deixa o Farol mostrar notificação. */
  notificacoesLigadas: boolean;
  /** A categoria "Recados" foi desligada nas configurações do Android. */
  categoriaDesligada: boolean;
  /** A categoria "Recados" ainda aparece por cima da tela (popup). */
  popupLiberado: boolean;
  /** O aparelho está em Não perturbe. */
  naoPerturbe: boolean;
}

interface FarolLocalizacaoPlugin {
  diagnostico(): Promise<Diagnostico>;
  pedirPermissao(opcoes: { qual: Permissao }): Promise<Permissoes>;
  pedirIsencaoDeBateria(): Promise<void>;
  pedirSemPausaPorDesuso(): Promise<void>;
  ativar(): Promise<void>;
  desativar(): Promise<void>;
  simular(opcoes: { evento: EventoSimulado }): Promise<void>;
}

export const localizacao = registerPlugin<FarolLocalizacaoPlugin>('FarolLocalizacao');

/** A coleta é nativa: no navegador não existe. */
export const temLocalizacaoNativa = Capacitor.getPlatform() === 'android';
