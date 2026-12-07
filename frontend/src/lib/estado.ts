import type { EstadoDoAparelho } from './grupo';

const segmentador = new Intl.Segmenter('pt-BR', { granularity: 'grapheme' });

/** Primeira letra ou emoji do nome, para quem não tem foto. */
export function inicial(nome: string): string {
  const primeiro = segmentador.segment(nome.trim())[Symbol.iterator]().next().value;
  return primeiro ? primeiro.segment.toLocaleUpperCase('pt-BR') : '?';
}

export function haQuanto(quando: string, agora = Date.now()): string {
  const minutos = Math.max(0, Math.round((agora - new Date(quando).getTime()) / 60_000));
  if (minutos < 1) return 'agora';
  if (minutos < 60) return `há ${minutos} min`;
  const horas = Math.round(minutos / 60);
  if (horas < 24) return `há ${horas} h`;
  const dias = Math.round(horas / 24);
  return dias === 1 ? 'há 1 dia' : `há ${dias} dias`;
}

/** Diz o fato, curto: "Em movimento, 62 km/h", "Parado · visto há 2 h". */
export function descrever(estado: EstadoDoAparelho | null, agora = Date.now()): string {
  if (!estado) return 'Sem posição ainda';

  const visto = haQuanto(estado.visto_em, agora);
  if (estado.estado === 'em_veiculo') {
    const kmh = estado.velocidade_ms === null ? null : Math.round(estado.velocidade_ms * 3.6);
    return `${kmh === null ? 'Em movimento' : `Em movimento, ${kmh} km/h`} · ${visto}`;
  }
  const onde = estado.lugar ? ` em ${estado.lugar}` : '';
  return `${estado.estado === 'andando' ? 'Andando' : 'Parado'}${onde} · ${visto}`;
}
