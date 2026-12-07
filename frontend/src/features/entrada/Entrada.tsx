import { type FormEvent, useState } from 'react';

import { Botao } from '@/components/Botao';
import { Campo } from '@/components/Campo';
import { Marca } from '@/components/Marca';
import { Aviso, Tela } from '@/components/Tela';
import { acesso, lerConvite, mensagemDe } from '@/lib/acesso';
import { SERVIDOR } from '@/lib/config';

type Modo = 'escolha' | 'entrar' | 'criar';

interface Props {
  nomeSugerido: string;
  convite: string | null;
  aoEntrar: (resultado: { chave: string | null }) => void;
}

export function Entrada({ nomeSugerido, convite, aoEntrar }: Props) {
  const [modo, setModo] = useState<Modo>(convite ? 'entrar' : 'escolha');

  if (modo === 'entrar') {
    return (
      <Entrar
        nomeSugerido={nomeSugerido}
        convite={convite}
        aoVoltar={() => setModo('escolha')}
        aoEntrar={aoEntrar}
      />
    );
  }
  if (modo === 'criar') {
    return (
      <Criar nomeSugerido={nomeSugerido} aoVoltar={() => setModo('escolha')} aoEntrar={aoEntrar} />
    );
  }

  return (
    <main className="flex min-h-dvh flex-col px-5 pt-[calc(env(safe-area-inset-top)+20px)] pb-[calc(env(safe-area-inset-bottom)+24px)]">
      <h1>
        <Marca />
      </h1>

      <section className="flex flex-1 flex-col justify-center gap-2">
        <h2 className="font-medium text-body text-ink">Este aparelho ainda não está em um grupo</h2>
        <p className="max-w-[34ch] text-body text-ink-soft">
          Entre com a chave que alguém do grupo mandou, ou crie um grupo novo.
        </p>
      </section>

      <div className="flex flex-col gap-2">
        <Botao variante="principal" onClick={() => setModo('entrar')}>
          Entrar com a chave
        </Botao>
        <Botao onClick={() => setModo('criar')}>Criar um grupo</Botao>
      </div>
    </main>
  );
}

function Entrar({ nomeSugerido, convite, aoVoltar, aoEntrar }: Props & { aoVoltar: () => void }) {
  const [texto, setTexto] = useState((convite && lerConvite(convite)) ?? '');
  const [nome, setNome] = useState(nomeSugerido);
  const [erro, setErro] = useState<string | null>(null);
  const [enviando, setEnviando] = useState(false);

  const enviar = async (evento: FormEvent) => {
    evento.preventDefault();
    setErro(null);
    // Colar a mensagem inteira com o link também vale: a chave é tirada de dentro dela.
    const chave = lerConvite(texto);
    if (!chave) {
      setErro('Isso não parece uma chave de grupo. Cole a chave ou o link do convite inteiro.');
      return;
    }
    setEnviando(true);
    try {
      await acesso.entrar({ urlDoServidor: SERVIDOR, chave, nomeDoAparelho: nome.trim() });
      aoEntrar({ chave: null });
    } catch (falha) {
      setErro(mensagemDe(falha));
      setEnviando(false);
    }
  };

  return (
    <Tela titulo="Entrar no grupo" aoVoltar={aoVoltar}>
      {erro && <Aviso>{erro}</Aviso>}
      <form onSubmit={enviar} className="flex flex-1 flex-col gap-4">
        <Campo
          rotulo="Chave ou link do convite"
          value={texto}
          onChange={(e) => setTexto(e.target.value)}
          type="password"
          required
        />
        <Campo
          rotulo="Nome deste aparelho"
          value={nome}
          onChange={(e) => setNome(e.target.value)}
          autoCapitalize="sentences"
          maxLength={80}
          ajuda="É como os outros vão ver este aparelho. Pode ter emoji."
          required
        />
        <div className="mt-auto pt-4">
          <Botao type="submit" variante="principal" className="w-full" disabled={enviando}>
            {enviando ? 'Entrando' : 'Entrar'}
          </Botao>
        </div>
      </form>
    </Tela>
  );
}

function Criar({
  nomeSugerido,
  aoVoltar,
  aoEntrar,
}: Pick<Props, 'nomeSugerido' | 'aoEntrar'> & { aoVoltar: () => void }) {
  const [segredo, setSegredo] = useState('');
  const [grupo, setGrupo] = useState('');
  const [nome, setNome] = useState(nomeSugerido);
  const [erro, setErro] = useState<string | null>(null);
  const [enviando, setEnviando] = useState(false);

  const enviar = async (evento: FormEvent) => {
    evento.preventDefault();
    setErro(null);
    setEnviando(true);
    try {
      const { chave } = await acesso.criarGrupo({
        urlDoServidor: SERVIDOR,
        segredo: segredo.trim(),
        nomeDoGrupo: grupo.trim(),
        nomeDoAparelho: nome.trim(),
      });
      aoEntrar({ chave });
    } catch (falha) {
      setErro(mensagemDe(falha));
      setEnviando(false);
    }
  };

  return (
    <Tela titulo="Criar um grupo" aoVoltar={aoVoltar}>
      {erro && <Aviso>{erro}</Aviso>}
      <form onSubmit={enviar} className="flex flex-1 flex-col gap-4">
        <Campo
          rotulo="Nome do grupo"
          value={grupo}
          onChange={(e) => setGrupo(e.target.value)}
          autoCapitalize="sentences"
          maxLength={80}
          placeholder="Família"
          required
        />
        <Campo
          rotulo="Nome deste aparelho"
          value={nome}
          onChange={(e) => setNome(e.target.value)}
          autoCapitalize="sentences"
          maxLength={80}
          required
        />
        <Campo
          rotulo="Segredo de instalação"
          value={segredo}
          onChange={(e) => setSegredo(e.target.value)}
          type="password"
          ajuda="Só quem publicou o Farol tem. Impede que qualquer pessoa crie grupos."
          required
        />
        <div className="mt-auto pt-4">
          <Botao type="submit" variante="principal" className="w-full" disabled={enviando}>
            {enviando ? 'Criando' : 'Criar grupo'}
          </Botao>
        </div>
      </form>
    </Tela>
  );
}
