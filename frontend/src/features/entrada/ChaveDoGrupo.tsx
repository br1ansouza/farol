import { Botao } from '@/components/Botao';
import { Tela } from '@/components/Tela';
import { acesso, montarConvite } from '@/lib/acesso';

interface Props {
  chave: string;
  servidor: string;
  aoConcluir: () => void;
}

/** A chave aparece uma vez: o aparelho não guarda e o servidor só tem o hash. */
export function ChaveDoGrupo({ chave, servidor, aoConcluir }: Props) {
  const convite = montarConvite({ servidor, chave });

  return (
    <Tela titulo="Convite do grupo">
      <section className="flex flex-1 flex-col gap-4">
        <p className="text-body text-ink-soft">
          Mande este convite para quem vai entrar. Ele aparece só agora: depois de sair desta tela,
          para convidar de novo é preciso gerar outro.
        </p>
        <p className="break-all rounded-lg border border-hairline bg-surface px-4 py-3 font-mono text-caption text-ink">
          {convite}
        </p>
        <p className="text-body text-ink-soft">
          O grupo aceita aparelhos novos por 24 horas e depois tranca sozinho. Quem entrar aparece
          para todos.
        </p>
      </section>

      <div className="flex flex-col gap-2">
        <Botao variante="principal" onClick={() => acesso.compartilhar({ texto: convite })}>
          Compartilhar convite
        </Botao>
        <Botao onClick={aoConcluir}>Concluir</Botao>
      </div>
    </Tela>
  );
}
