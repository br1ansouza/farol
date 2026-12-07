import { type PluginListenerHandle, registerPlugin } from '@capacitor/core';

export interface AparelhoNoMapa {
  id: string;
  lat: number;
  lon: number;
  inicial: string;
  foto?: string;
  selecionado: boolean;
}

interface FarolMapaPlugin {
  mostrar(opcoes: {
    regiao: { x: number; y: number; largura: number; altura: number };
    escuro: boolean;
  }): Promise<void>;
  esconder(): Promise<void>;
  definirAparelhos(opcoes: { aparelhos: AparelhoNoMapa[] }): Promise<void>;
  definirLugares(opcoes: { lugares: { lat: number; lon: number; raioM: number }[] }): Promise<void>;
  definirTracado(opcoes: { pontos: [number, number][] }): Promise<void>;
  centro(): Promise<{ lat: number; lon: number }>;
  focar(opcoes: { lat: number; lon: number }): Promise<void>;
  addListener(
    evento: 'aparelhoTocado',
    aoReceber: (dados: { id: string }) => void,
  ): Promise<PluginListenerHandle>;
}

export const mapa = registerPlugin<FarolMapaPlugin>('FarolMapa');
