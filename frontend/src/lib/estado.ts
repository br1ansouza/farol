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

const kmh = (ms: number) => Math.round(ms * 3.6);

export function duracao(segundos: number): string {
  const minutos = Math.max(1, Math.round(segundos / 60));
  if (minutos < 60) return `${minutos} min`;
  const resto = minutos % 60;
  return resto === 0
    ? `${Math.floor(minutos / 60)} h`
    : `${Math.floor(minutos / 60)} h ${resto} min`;
}

export function distancia(metros: number): string {
  return metros < 1000
    ? `${Math.round(metros / 10) * 10} m`
    : `${(metros / 1000).toLocaleString('pt-BR', { maximumFractionDigits: 1 })} km`;
}

/** "Casa → Trabalho" quando os dois lados são lugares do grupo; senão, o que houver. */
export function trajeto(origem: string | null, destino: string | null): string {
  if (origem && destino) return `${origem} → ${destino}`;
  if (origem) return `Saiu de ${origem}`;
  if (destino) return `Chegou em ${destino}`;
  return 'Percurso';
}

export function resumo(percurso: {
  duracao_s: number;
  distancia_m: number;
  velocidade_media_ms: number;
  velocidade_maxima_ms: number;
}): string {
  return [
    duracao(percurso.duracao_s),
    distancia(percurso.distancia_m),
    `média ${kmh(percurso.velocidade_media_ms)} km/h`,
    `máxima ${kmh(percurso.velocidade_maxima_ms)} km/h`,
  ].join(' · ');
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
