import { Capacitor, registerPlugin } from '@capacitor/core';

export type Estado = 'parado' | 'andando' | 'em_veiculo';
export type Coleta = 'batimento' | 'balanceada' | 'alta_precisao';
export type Permissao = 'localizacao' | 'segundoPlano' | 'atividade' | 'notificacoes';
export type EventoSimulado = 'em_veiculo' | 'a_pe' | 'parado' | 'saiu_da_cerca';

export interface Permissoes {
  localizacao: boolean;
  segundoPlano: boolean;
  atividade: boolean;
  notificacoes: 'granted' | 'denied' | 'prompt' | 'prompt-with-rationale';
  isentoDeBateria: boolean;
}

export interface PosicaoRecente {
  emMs: number;
  precisaoM: number;
  velocidadeMs: number | null;
  estado: Estado;
}

export interface Diagnostico {
  ativo: boolean;
  configurado: boolean;
  estado: Estado;
  coleta: Coleta;
  economia: boolean;
  cercaArmada: boolean;
  fila: number;
  bateria: number | null;
  contadores: Record<string, number>;
  ultimas: PosicaoRecente[];
  permissoes: Permissoes;
  depuravel: boolean;
}

interface FarolLocalizacaoPlugin {
  diagnostico(): Promise<Diagnostico>;
  configurar(opcoes: { urlDoServidor: string; token: string }): Promise<void>;
  pedirPermissao(opcoes: { qual: Permissao }): Promise<Permissoes>;
  pedirIsencaoDeBateria(): Promise<void>;
  ativar(): Promise<void>;
  desativar(): Promise<void>;
  simular(opcoes: { evento: EventoSimulado }): Promise<void>;
}

export const localizacao = registerPlugin<FarolLocalizacaoPlugin>('FarolLocalizacao');

/** A coleta é nativa: no navegador não existe. */
export const temLocalizacaoNativa = Capacitor.getPlatform() === 'android';
