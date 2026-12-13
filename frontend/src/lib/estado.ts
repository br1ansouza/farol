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

/** "08:40", na hora local do aparelho de quem olha. */
export const horaDe = (instante: string) => hora.format(new Date(instante));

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

interface NumerosDoPercurso {
  duracao_s: number;
  distancia_m: number;
  velocidade_media_ms: number;
  velocidade_maxima_ms: number | null;
  // Ausentes no que ficou guardado por uma versão anterior do app.
  modo?: 'veiculo' | 'a_pe';
  parado_s?: number;
}

export const aPe = (percurso: NumerosDoPercurso) => percurso.modo === 'a_pe';

/**
 * O quarto número do cartão: a máxima em veículo; a pé, onde a leitura não traz
 * velocidade, o tempo parado no caminho.
 */
export function destaque(percurso: NumerosDoPercurso): { valor: string; rotulo: string } {
  if (!aPe(percurso) && percurso.velocidade_maxima_ms !== null)
    return { valor: velocidade(percurso.velocidade_maxima_ms), rotulo: 'Máxima' };
  const parado = percurso.parado_s ?? 0;
  return { valor: parado < 60 ? '0 min' : duracao(parado), rotulo: 'Parado' };
}

export function resumo(percurso: NumerosDoPercurso): string {
  const parado = percurso.parado_s ?? 0;
  return [
    aPe(percurso) ? 'A pé' : null,
    duracao(percurso.duracao_s),
    distancia(percurso.distancia_m),
    `média ${kmh(percurso.velocidade_media_ms)} km/h`,
    percurso.velocidade_maxima_ms === null
      ? null
      : `máxima ${kmh(percurso.velocidade_maxima_ms)} km/h`,
    parado >= 60 ? `parado ${duracao(parado)}` : null,
  ]
    .filter((parte) => parte !== null)
    .join(' · ');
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

// Parado, o aparelho manda uma posição a cada 15 a 60 minutos, e o Android pode
// atrasar o envio. Sem notícia por mais tempo que isto, a posição na tela já não
// diz onde a pessoa está: celular desligado, sem rede ou com o app encerrado.
const SEM_SINAL_MS = 3 * 60 * 60_000;

/** O aparelho parou de dar notícia: o que se sabe dele é de horas atrás. */
export function semSinal(estado: EstadoDoAparelho | null, agora = Date.now()): boolean {
  return estado !== null && agora - new Date(estado.visto_em).getTime() > SEM_SINAL_MS;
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
  // "Em Casa há 9 h" seria afirmar o que ninguém sabe mais.
  if (semSinal(estado, agora)) {
    const visto = haQuanto(estado.visto_em, agora);
    return {
      titulo: 'Sem sinal',
      detalhe: estado.lugar ? `Visto em ${estado.lugar} ${visto}` : `Visto ${visto}`,
    };
  }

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
  if (semSinal(estado, agora)) return `${titulo} · visto ${haQuanto(estado.visto_em, agora)}`;
  return estado.estado === 'em_veiculo' ? `${titulo} · em movimento` : `${titulo} ${detalhe}`;
}
