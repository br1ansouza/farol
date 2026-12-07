import { type ChangeEvent, type FormEvent, useRef, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { useAvisar } from '@/components/Avisos';
import { Botao } from '@/components/Botao';
import { Campo } from '@/components/Campo';
import { Aviso, Tela } from '@/components/Tela';
import { mensagemDe } from '@/lib/acesso';
import { prepararFoto } from '@/lib/foto';
import { type Aparelho, enviarFoto, removerFoto, renomear } from '@/lib/grupo';

interface Props {
  aparelho: Aparelho;
  aoVoltar: () => void;
  aoMudar: () => Promise<void>;
}

export function Perfil({ aparelho, aoVoltar, aoMudar }: Props) {
  const [nome, setNome] = useState(aparelho.nome);
  const [erro, setErro] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const seletor = useRef<HTMLInputElement>(null);
  const avisar = useAvisar();

  const executar = async (acao: () => Promise<unknown>) => {
    setErro(null);
    setOcupado(true);
    try {
      await acao();
      await aoMudar();
    } catch (falha) {
      setErro(mensagemDe(falha));
    } finally {
      setOcupado(false);
    }
  };

  const aoEscolher = (evento: ChangeEvent<HTMLInputElement>) => {
    const arquivo = evento.target.files?.[0];
    evento.target.value = '';
    if (arquivo) {
      void executar(async () => {
        await enviarFoto(await prepararFoto(arquivo));
        avisar('Foto atualizada');
      });
    }
  };

  const salvarNome = (evento: FormEvent) => {
    evento.preventDefault();
    void executar(async () => {
      await renomear(nome.trim());
      avisar('Nome salvo');
    });
  };

  return (
    <Tela titulo="Este aparelho" aoVoltar={aoVoltar}>
      {erro && <Aviso>{erro}</Aviso>}

      <section className="flex items-center gap-4">
        <Avatar
          aparelhoId={aparelho.id}
          nome={aparelho.nome}
          fotoHash={aparelho.foto_hash}
          tamanho={112}
        />
        <div className="flex flex-col gap-2">
          {/* O seletor do sistema entrega só a imagem escolhida: o app não pede acesso à galeria. */}
          <input
            ref={seletor}
            type="file"
            accept="image/*"
            className="hidden"
            onChange={aoEscolher}
          />
          <Botao disabled={ocupado} onClick={() => seletor.current?.click()}>
            {aparelho.foto_hash ? 'Trocar foto' : 'Escolher foto'}
          </Botao>
          {aparelho.foto_hash && (
            <Botao disabled={ocupado} onClick={() => executar(removerFoto)}>
              Remover foto
            </Botao>
          )}
        </div>
      </section>

      <p className="text-caption text-ink-soft">
        Nome e foto aparecem para todos do grupo, na lista e no mapa. A foto é reduzida aqui no
        aparelho e sobe sem a localização de onde foi tirada.
      </p>

      <form onSubmit={salvarNome} className="flex flex-col gap-3">
        <Campo
          rotulo="Nome"
          value={nome}
          onChange={(e) => setNome(e.target.value)}
          autoCapitalize="sentences"
          maxLength={80}
          ajuda="Até 40 caracteres. Pode ter emoji."
          required
        />
        <Botao
          type="submit"
          variante="principal"
          disabled={ocupado || nome.trim() === aparelho.nome}
        >
          Salvar nome
        </Botao>
      </form>
    </Tela>
  );
}
