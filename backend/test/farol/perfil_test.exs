defmodule Farol.PerfilTest do
  use Farol.DataCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso.Limite
  alias Farol.Perfil
  alias Farol.Perfil.Imagem
  alias Vix.Vips.{Image, MutableImage, Operation}

  setup do
    Limite.zerar()
    :ok
  end

  # JPEG gerado na hora, com EXIF de GPS inventado, como sairia de uma câmera.
  defp jpeg_com_gps(largura \\ 800, altura \\ 600) do
    {:ok, imagem} = Operation.black(largura, altura, bands: 3)

    {:ok, com_gps} =
      Image.mutate(
        imagem,
        &MutableImage.set(&1, "exif-ifd3-GPSLatitude", :gchararray, "30/1 30/1 0/1")
      )

    {:ok, bytes} = Image.write_to_buffer(com_gps, ".jpg")
    bytes
  end

  defp campos(bytes) do
    {:ok, imagem} = Image.new_from_buffer(bytes)
    {:ok, nomes} = Image.header_field_names(imagem)
    {imagem, nomes}
  end

  describe "Imagem.processar/1" do
    test "recodifica em WebP quadrado e remove todos os metadados" do
      original = jpeg_com_gps()
      {_, campos_do_original} = campos(original)
      assert Enum.any?(campos_do_original, &String.starts_with?(&1, "exif-"))

      assert {:ok, %{pequena: pequena, media: media, hash: hash}} = Imagem.processar(original)

      for {bytes, lado} <- [{pequena, 96}, {media, 320}] do
        {imagem, nomes} = campos(bytes)
        assert {Image.width(imagem), Image.height(imagem)} == {lado, lado}
        assert {:ok, "webpload_buffer"} = Image.header_value(imagem, "vips-loader")

        refute Enum.any?(
                 nomes,
                 &(String.starts_with?(&1, "exif-") or
                     &1 in ["exif-data", "xmp-data", "iptc-data"])
               )
      end

      assert byte_size(hash) == 22
    end

    test "recusa o que não é imagem, tipo não aceito, arquivo e dimensão grandes demais" do
      assert :error =
               Imagem.processar(
                 "<svg xmlns=\"http://www.w3.org/2000/svg\"><script>alert(1)</script></svg>"
               )

      assert :error = Imagem.processar("<html><body>oi</body></html>")
      assert :error = Imagem.processar(:crypto.strong_rand_bytes(1_000))
      assert :error = Imagem.processar(:binary.copy(<<0>>, 180_001))

      {:ok, gif} =
        Operation.black(10, 10) |> then(fn {:ok, i} -> Image.write_to_buffer(i, ".gif") end)

      assert :error = Imagem.processar(gif)

      # Poucos bytes no arquivo, dezenas de megapixels ao descompactar.
      {:ok, bomba} =
        Operation.black(9_000, 9_000) |> then(fn {:ok, i} -> Image.write_to_buffer(i, ".png") end)

      assert byte_size(bomba) < 180_000
      assert :error = Imagem.processar(bomba)
    end
  end

  test "troca, lê e remove a foto do próprio aparelho" do
    %{aparelho: aparelho} = grupo_fixture()

    assert {:ok, hash} = Perfil.trocar_foto(aparelho, jpeg_com_gps())
    assert {:ok, pequena} = Perfil.foto(aparelho, aparelho.id, :pequena)
    assert {:ok, media} = Perfil.foto(aparelho, aparelho.id, :media)
    assert byte_size(pequena) < byte_size(media) + 1
    assert Repo.reload!(aparelho).foto_hash == hash

    assert :ok = Perfil.remover_foto(aparelho)
    assert {:error, :nao_encontrado} = Perfil.foto(aparelho, aparelho.id, :pequena)
    assert Repo.reload!(aparelho).foto_hash == nil
  end

  test "foto de um grupo não é servida para outro" do
    %{aparelho: de_a} = grupo_fixture("A")
    %{aparelho: de_b, chave: chave_b} = grupo_fixture("B")
    %{aparelho: outro_de_b} = entrar_fixture(chave_b)
    {:ok, _} = Perfil.trocar_foto(de_b, jpeg_com_gps())

    assert {:ok, _} = Perfil.foto(outro_de_b, de_b.id, :pequena)
    assert {:error, :nao_encontrado} = Perfil.foto(de_a, de_b.id, :pequena)
  end

  test "remover o aparelho apaga a foto" do
    %{aparelho: dono, chave: chave} = grupo_fixture()
    %{aparelho: visita} = entrar_fixture(chave)
    {:ok, _} = Perfil.trocar_foto(visita, jpeg_com_gps())

    :ok = Farol.Acesso.remover_aparelho(dono, visita.id)

    assert Repo.aggregate(Farol.Perfil.Foto, :count) == 0
  end

  test "limita envios de foto por aparelho" do
    %{aparelho: aparelho} = grupo_fixture()
    foto = jpeg_com_gps(64, 64)
    for _ <- 1..10, do: {:ok, _} = Perfil.trocar_foto(aparelho, foto)

    assert {:error, :muitas_tentativas} = Perfil.trocar_foto(aparelho, foto)
  end

  test "renomear aceita emoji e recusa nome inválido" do
    %{aparelho: aparelho} = grupo_fixture()

    assert {:ok, %{nome: "Brian 🏍️ / moto"}} = Perfil.renomear(aparelho, " Brian 🏍️ / moto ")
    assert {:error, :invalido} = Perfil.renomear(aparelho, "")
    assert {:error, :invalido} = Perfil.renomear(aparelho, String.duplicate("a", 41))
    assert Repo.reload!(aparelho).nome == "Brian 🏍️ / moto"
  end

  test "aparelho não pode se chamar como o app" do
    %{aparelho: dono} = Farol.AcessoFixtures.grupo_fixture()

    assert {:error, :invalido} = Farol.Perfil.renomear(dono, "Farol")
    assert {:error, :invalido} = Farol.Perfil.renomear(dono, "  farol ")
    assert {:ok, %{nome: "Farol da Barra"}} = Farol.Perfil.renomear(dono, "Farol da Barra")
  end
end
