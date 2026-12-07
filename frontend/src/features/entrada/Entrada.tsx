import { type FormEvent, useState } from 'react';

import { Botao } from '@/components/Botao';
import { Campo } from '@/components/Campo';
import { Marca } from '@/components/Marca';
import { Aviso, Tela } from '@/components/Tela';
import { acesso, hostDe, lerConvite, mensagemDe } from '@/lib/acesso';

type Modo = 'escolha' | 'entrar' | 'criar';

interface Props {
  nomeSugerido: string;
  convite: string | null;
  aoEntrar: (resultado: { chave: string | null; servidor: string }) => void;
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
          Entre com a chave que alguém do grupo mandou, ou crie um grupo novo no seu servidor.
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

function Entrar({
  nomeSugerido,
  convite,
  aoVoltar,
  aoEntrar,
}: Omit<Props, 'convite'> & { convite: string | null; aoVoltar: () => void }) {
  const lido = convite ? lerConvite(convite) : {};
  const [texto, setTexto] = useState(lido.chave ?? '');
  const [servidor, setServidor] = useState(lido.servidor ?? '');
  const [nome, setNome] = useState(nomeSugerido);
  const [erro, setErro] = useState<string | null>(null);
  const [enviando, setEnviando] = useState(false);

  // Colar o link inteiro preenche chave e servidor de uma vez.
  const aoMudarChave = (valor: string) => {
    const convite = lerConvite(valor);
    setTexto(convite.chave ?? valor);
    if (convite.servidor) setServidor(convite.servidor);
  };

  const enviar = async (evento: FormEvent) => {
    evento.preventDefault();
    setErro(null);
    setEnviando(true);
    try {
      const urlDoServidor = servidor.trim().replace(/\/+$/, '');
      await acesso.entrar({ urlDoServidor, chave: texto.trim(), nomeDoAparelho: nome.trim() });
      aoEntrar({ chave: null, servidor: urlDoServidor });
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
          onChange={(e) => aoMudarChave(e.target.value)}
          type="password"
          required
        />
        <Campo
          rotulo="Servidor"
          value={servidor}
          onChange={(e) => setServidor(e.target.value)}
          inputMode="url"
          placeholder="https://"
          ajuda="Vem preenchido quando você cola o link do convite."
          required
        />
        {hostDe(servidor.trim()) && (
          <p className="rounded-lg border border-hairline px-4 py-3 text-body text-ink-soft">
            Este aparelho vai enviar a localização para{' '}
            <strong className="break-all font-medium text-ink">{hostDe(servidor.trim())}</strong>.
            Só entre se reconhecer esse endereço.
          </p>
        )}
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
  const [servidor, setServidor] = useState('');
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
      const urlDoServidor = servidor.trim().replace(/\/+$/, '');
      const { chave } = await acesso.criarGrupo({
        urlDoServidor,
        segredo: segredo.trim(),
        nomeDoGrupo: grupo.trim(),
        nomeDoAparelho: nome.trim(),
      });
      aoEntrar({ chave, servidor: urlDoServidor });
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
          rotulo="Servidor"
          value={servidor}
          onChange={(e) => setServidor(e.target.value)}
          inputMode="url"
          placeholder="https://"
          required
        />
        <Campo
          rotulo="Segredo de instalação"
          value={segredo}
          onChange={(e) => setSegredo(e.target.value)}
          type="password"
          ajuda="Definido por quem publicou o servidor."
          required
        />
        <Campo
          rotulo="Nome do grupo"
          value={grupo}
          onChange={(e) => setGrupo(e.target.value)}
          autoCapitalize="sentences"
          maxLength={80}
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
        <div className="mt-auto pt-4">
          <Botao type="submit" variante="principal" className="w-full" disabled={enviando}>
            {enviando ? 'Criando' : 'Criar grupo'}
          </Botao>
        </div>
      </form>
    </Tela>
  );
}
