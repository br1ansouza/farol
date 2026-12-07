const LADO = 320;
const QUALIDADE = 0.82;

/**
 * Recorta a imagem escolhida em um quadrado pequeno, no próprio aparelho, antes
 * de enviar: sobe poucos kB e sem os metadados do arquivo original.
 */
export async function prepararFoto(arquivo: File): Promise<string> {
  const imagem = await createImageBitmap(arquivo, { imageOrientation: 'from-image' });
  try {
    const lado = Math.min(imagem.width, imagem.height);
    const tela = new OffscreenCanvas(LADO, LADO);
    const contexto = tela.getContext('2d');
    if (!contexto) throw new Error('Não foi possível preparar a foto.');

    contexto.drawImage(
      imagem,
      (imagem.width - lado) / 2,
      (imagem.height - lado) / 2,
      lado,
      lado,
      0,
      0,
      LADO,
      LADO,
    );
    const blob = await tela.convertToBlob({ type: 'image/webp', quality: QUALIDADE });
    return emBase64(await blob.arrayBuffer());
  } finally {
    imagem.close();
  }
}

function emBase64(dados: ArrayBuffer): string {
  let texto = '';
  for (const byte of new Uint8Array(dados)) texto += String.fromCharCode(byte);
  return btoa(texto);
}
