defmodule Farol.AparelhoSimulado do
  @moduledoc """
  Gera as leituras que o app mandaria ao longo de um roteiro de paradas e
  deslocamentos, imitando como a coleta nativa funciona (`MaquinaDeEstados.kt`):

    * parado, só uma leitura de rede a cada meia hora, imprecisa;
    * a saída da cerca de 150 m é percebida com dois minutos de atraso;
    * daí em diante, leitura de rede a cada 75 s, sem velocidade e só se o
      aparelho andou 25 m, até o deslocamento mostrar que é veículo;
    * em veículo, GPS a cada 5 s, até ficar quatro minutos no mesmo ponto.

  Tudo acontece numa linha rumo ao norte, em coordenadas inventadas. O ruído
  vem de uma semente fixa: o mesmo roteiro dá sempre as mesmas leituras.
  """

  @inicio ~U[2026-12-07 08:00:00.000000Z]
  @metros_por_grau 111_195.08

  @raio_da_cerca_m 150
  @atraso_da_cerca_s 120
  @batimento_s 1_800
  @intervalo_de_rede_s 75
  @deslocamento_minimo_m 25
  @velocidade_de_veiculo_ms 7.0
  @raio_de_parada_m 60
  @tempo_para_parar_s 240
  @semaforo_a_cada_m 900
  @semaforo_s 25

  def inicio, do: @inicio

  @doc """
  `roteiro` é uma lista de `{:ficar, segundos}`, `{:dirigir, metros, m/s}` e
  `{:andar, metros, m/s}`; metros negativos voltam para o sul. Devolve as
  leituras e, para conferência, os deslocamentos de verdade com início, fim e
  distância.
  """
  def simular(roteiro, semente \\ 1) do
    :rand.seed(:exsss, {semente, 7, 13})
    {verdade, deslocamentos} = verdade(roteiro)
    %{leituras: coletar(verdade), deslocamentos: deslocamentos}
  end

  # Onde o aparelho está de verdade, segundo a segundo.
  defp verdade(roteiro) do
    {instantes, deslocamentos, _t, _m} =
      Enum.reduce(roteiro, {[], [], 0, 0.0}, fn passo, {instantes, deslocamentos, t, m} ->
        novos = passo(passo, t, m)
        ultimo = List.last(novos)

        deslocamentos =
          case passo do
            {:ficar, _} ->
              deslocamentos

            {modo, metros, _} ->
              [%{modo: modo, de_s: t, ate_s: ultimo.t, metros: abs(metros)} | deslocamentos]
          end

        {[novos | instantes], deslocamentos, ultimo.t + 1, ultimo.m}
      end)

    {instantes |> Enum.reverse() |> List.flatten(), Enum.reverse(deslocamentos)}
  end

  defp passo({:ficar, segundos}, t, m),
    do: for(s <- 0..(segundos - 1), do: %{t: t + s, m: m, v: 0.0})

  defp passo({:andar, metros, velocidade}, t, m), do: andar(metros, velocidade, t, m, nil)

  defp passo({:dirigir, metros, velocidade}, t, m),
    do: andar(metros, velocidade, t, m, @semaforo_a_cada_m)

  defp andar(metros, velocidade, t, m, semaforo_a_cada) do
    sentido = if metros >= 0, do: 1, else: -1
    total = abs(metros)

    {t, 0.0, 0}
    |> Stream.unfold(&avancar(&1, total, velocidade, semaforo_a_cada))
    |> Enum.map(fn {t, feito, v} -> %{t: t, m: m + sentido * feito, v: v} end)
  end

  defp avancar({_t, feito, _espera}, total, _velocidade, _semaforo) when feito >= total, do: nil

  # Parado no semáforo.
  defp avancar({t, feito, espera}, _total, _velocidade, _semaforo) when espera > 0,
    do: {{t, feito, 0.0}, {t + 1, feito, espera - 1}}

  defp avancar({t, feito, _espera}, total, velocidade, semaforo_a_cada) do
    proximo = min(feito + velocidade, total)
    espera = if semaforo?(feito, proximo, total, semaforo_a_cada), do: @semaforo_s, else: 0
    {{t, proximo, velocidade}, {t + 1, proximo, espera}}
  end

  defp semaforo?(_feito, _proximo, _total, nil), do: false

  defp semaforo?(feito, proximo, total, a_cada),
    do: proximo < total and trunc(proximo / a_cada) > trunc(feito / a_cada)

  # O que o aparelho registra, dado onde ele está de verdade.
  defp coletar([primeiro | _] = verdade) do
    situacao = %{
      estado: :parado,
      cerca: primeiro.m,
      saiu_em: nil,
      proxima: 0,
      ultima_de_rede: nil,
      ancora: nil
    }

    {leituras, _situacao} = Enum.flat_map_reduce(verdade, situacao, &instante/2)
    leituras
  end

  defp instante(real, %{estado: :parado} = s) do
    saiu_em = s.saiu_em || if(abs(real.m - s.cerca) > @raio_da_cerca_m, do: real.t)

    cond do
      saiu_em != nil and real.t >= saiu_em + @atraso_da_cerca_s ->
        instante(real, %{s | estado: :andando, saiu_em: nil, proxima: real.t, ancora: nil})

      real.t >= s.proxima ->
        {[leitura(real, :rede_fraca, "parado")],
         %{s | saiu_em: saiu_em, proxima: real.t + @batimento_s}}

      true ->
        {[], %{s | saiu_em: saiu_em}}
    end
  end

  defp instante(real, %{estado: :andando} = s) do
    anterior = s.ultima_de_rede
    andou? = anterior == nil or abs(real.m - anterior.m) >= @deslocamento_minimo_m

    if real.t >= s.proxima and andou? do
      rapido? =
        anterior != nil and real.t - anterior.t >= 30 and
          abs(real.m - anterior.m) / (real.t - anterior.t) >= @velocidade_de_veiculo_ms

      estado = if rapido?, do: :em_veiculo, else: :andando
      nome = if rapido?, do: "em_veiculo", else: "andando"

      {[leitura(real, :rede, nome)],
       %{s | estado: estado, ultima_de_rede: real, proxima: real.t + proxima(estado), ancora: nil}}
    else
      {[], s}
    end
  end

  defp instante(real, %{estado: :em_veiculo, proxima: proxima} = s) when real.t < proxima,
    do: {[], s}

  defp instante(real, %{estado: :em_veiculo} = s) do
    no_lugar? = no_mesmo_lugar?(real, s.ancora)

    if no_lugar? and real.t - s.ancora.t >= @tempo_para_parar_s do
      parado = %{
        s
        | estado: :parado,
          cerca: real.m,
          saiu_em: nil,
          proxima: real.t + @batimento_s,
          ultima_de_rede: nil
      }

      {[leitura(real, :gps, "parado")], parado}
    else
      ancora = if no_lugar?, do: s.ancora, else: real
      {[leitura(real, :gps, "em_veiculo")], %{s | ancora: ancora, proxima: real.t + 5}}
    end
  end

  defp no_mesmo_lugar?(_real, nil), do: false

  defp no_mesmo_lugar?(real, ancora),
    do: abs(real.m - ancora.m) <= @raio_de_parada_m and real.v <= 1.0

  defp proxima(:em_veiculo), do: 5
  defp proxima(:andando), do: @intervalo_de_rede_s

  defp leitura(real, fonte, estado) do
    {ruido, precisao, velocidade} =
      case fonte do
        :gps -> {4.0, 6.0 + :rand.uniform() * 6, max(real.v + :rand.normal() * 0.2, 0.0)}
        :rede -> {18.0, 25.0 + :rand.uniform() * 20, nil}
        :rede_fraca -> {35.0, 50.0 + :rand.uniform() * 40, nil}
      end

    %{
      em: DateTime.add(@inicio, real.t * 1_000 + :rand.uniform(999), :millisecond),
      lat: -30.5 + (real.m + :rand.normal() * ruido) / @metros_por_grau,
      lon: -20.25 + :rand.normal() * ruido / @metros_por_grau,
      precisao_m: precisao,
      velocidade_ms: velocidade,
      estado: estado
    }
  end
end
