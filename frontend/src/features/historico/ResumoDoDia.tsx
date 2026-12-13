import { useContagem } from '@/lib/animacao';
import { distancia, duracao } from '@/lib/estado';
import type { ResumoDoDia as Resumo } from '@/lib/historico';

/** O dia em três números, que sobem até o valor em vez de aparecer prontos. */
export function ResumoDoDia({ resumo }: { resumo: Resumo }) {
  const viagens = useContagem(resumo.viagens);
  const metros = useContagem(resumo.distancia_m);
  const segundos = useContagem(resumo.em_viagem_s);

  return (
    <dl className="grid grid-cols-3 gap-2">
      <Numero
        rotulo={resumo.viagens === 1 ? 'viagem' : 'viagens'}
        valor={String(Math.round(viagens))}
      />
      <Numero rotulo="percorridos" valor={distancia(metros)} />
      <Numero rotulo="a caminho" valor={resumo.em_viagem_s === 0 ? '0 min' : duracao(segundos)} />
    </dl>
  );
}

function Numero({ valor, rotulo }: { valor: string; rotulo: string }) {
  return (
    <div className="flex min-w-0 flex-col-reverse">
      <dt className="text-caption text-ink-faint">{rotulo}</dt>
      <dd className="truncate font-semibold text-ink text-title tabular-nums">{valor}</dd>
    </div>
  );
}
