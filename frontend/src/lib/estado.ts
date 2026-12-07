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

export const velocidade = (ms: number) => `${kmh(ms)} km/h`;

const hora = new Intl.DateTimeFormat('pt-BR', { hour: '2-digit', minute: '2-digit' });
const diaDaSemana = new Intl.DateTimeFormat('pt-BR', {
  weekday: 'short',
  day: '2-digit',
  month: '2-digit',
});

/** "Hoje, 12:17", "Ontem, 08:40" ou "sex., 04/12, 19:05". */
export function quandoFoi(instante: string, agora = Date.now()): string {
  const data = new Date(instante);
  const inicioDeHoje = new Date(agora);
  inicioDeHoje.setHours(0, 0, 0, 0);
  const diasAtras = Math.ceil((inicioDeHoje.getTime() - data.getTime()) / 86_400_000);
  const dia = diasAtras <= 0 ? 'Hoje' : diasAtras === 1 ? 'Ontem' : diaDaSemana.format(data);
  return `${dia}, ${hora.format(data)}`;
}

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

export function haQuantoTempo(desde: string, agora = Date.now()): string {
  const minutos = Math.max(0, Math.round((agora - new Date(desde).getTime()) / 60_000));
  if (minutos < 1) return 'agora há pouco';
  if (minutos < 60) return `há ${minutos} min`;
  const horas = Math.floor(minutos / 60);
  const resto = minutos % 60;
  if (horas < 24) return resto === 0 ? `há ${horas} h` : `há ${horas} h ${resto} min`;
  const dias = Math.round(horas / 24);
  return dias === 1 ? 'há 1 dia' : `há ${dias} dias`;
}

/**
 * O que importa sobre um aparelho, em duas linhas: a velocidade se está em
 * movimento, ou onde está e há quanto tempo.
 */
export function situacao(
  estado: EstadoDoAparelho | null,
  agora = Date.now(),
  pausado = false,
): { titulo: string; detalhe: string } {
  if (!estado)
    return { titulo: 'Sem posição ainda', detalhe: 'Aparece quando este aparelho compartilhar.' };
  // Quem pausou não está "parado em casa": a última posição pode já não valer.
  if (pausado)
    return { titulo: 'Pausado', detalhe: `Última posição ${haQuanto(estado.visto_em, agora)}` };

  const tempo = haQuantoTempo(estado.desde, agora);
  if (estado.estado === 'em_veiculo') {
    return {
      titulo: estado.velocidade_ms === null ? 'Em movimento' : `${kmh(estado.velocidade_ms)} km/h`,
      detalhe: `Em movimento ${tempo}`,
    };
  }
  if (estado.estado === 'andando') {
    return { titulo: estado.lugar ? `Andando em ${estado.lugar}` : 'Andando', detalhe: tempo };
  }
  return { titulo: estado.lugar ? `Em ${estado.lugar}` : 'Parado', detalhe: tempo };
}

/** A situação em uma linha, para a lista: "62 km/h", "Em Casa há 2 h". */
export function descrever(
  estado: EstadoDoAparelho | null,
  agora = Date.now(),
  pausado = false,
): string {
  const { titulo, detalhe } = situacao(estado, agora, pausado);
  if (!estado) return titulo;
  if (pausado) return `${titulo} · ${detalhe.toLocaleLowerCase('pt-BR')}`;
  return estado.estado === 'em_veiculo' ? `${titulo} · em movimento` : `${titulo} ${detalhe}`;
}
