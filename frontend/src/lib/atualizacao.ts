import { registerPlugin } from '@capacitor/core';

export interface Verificacao {
  versaoInstalada: string;
  versaoPublicada: string;
  publicadaEm: string;
  disponivel: boolean;
}

interface FarolAtualizacaoPlugin {
  versao(): Promise<{ versaoInstalada: string }>;
  verificar(): Promise<Verificacao>;
  baixarEInstalar(): Promise<void>;
}

export const atualizacao = registerPlugin<FarolAtualizacaoPlugin>('FarolAtualizacao');
