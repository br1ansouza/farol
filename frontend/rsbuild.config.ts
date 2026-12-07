import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig } from '@rsbuild/core';
import { pluginReact } from '@rsbuild/plugin-react';
import { pluginTailwindcss } from '@rsbuild/plugin-tailwindcss';

const rootDir = dirname(fileURLToPath(import.meta.url));
const WEB_PORT = Number(process.env.WEB_PORT ?? 5173);
const isProd = process.env.NODE_ENV === 'production';
const TILES = 'https://tiles.openfreemap.org';
// Servidor publicado no Render. Para testar contra a máquina local: PUBLIC_API_URL=http://127.0.0.1:4000.
const SERVIDOR = process.env.PUBLIC_API_URL || 'https://farol-api-vtcz.onrender.com';

// Só no pacote final: em desenvolvimento o recarregamento do Rsbuild usa
// WebSocket e estilo embutido, que esta política bloquearia.
const csp = [
  "default-src 'self'",
  "script-src 'self'",
  "style-src 'self'",
  `img-src 'self' data: blob: ${TILES}`,
  // O servidor é escolhido por quem usa, então o tempo real aceita qualquer destino com TLS.
  // Sem TLS, só a própria máquina (desenvolvimento). O mapa baixa estilo e tiles do provedor.
  `connect-src 'self' wss: ws://127.0.0.1:* ws://localhost:* ${TILES}`,
  // O mapa desenha em um worker criado a partir de blob.
  "worker-src 'self' blob:",
  "child-src 'self' blob:",
  "object-src 'none'",
  "base-uri 'none'",
  "form-action 'none'",
].join('; ');

export default defineConfig({
  plugins: [pluginReact(), pluginTailwindcss()],
  resolve: {
    alias: {
      '@': resolve(rootDir, 'src'),
    },
  },
  source: {
    entry: {
      index: './src/app/main.tsx',
    },
    define: {
      'process.env.PUBLIC_API_URL': JSON.stringify(SERVIDOR),
    },
  },
  tools: {
    rspack: {
      // O MapLibre monta o endereço do próprio worker em tempo de execução e o
      // empacotador avisa que não sabe qual arquivo é. Aqui o worker é informado
      // à mão (setWorkerUrl em MapaGl.tsx), então esse aviso não se aplica.
      ignoreWarnings: [{ module: /maplibre-gl\.mjs$/, message: /Dynamic module path/ }],
    },
  },
  output: {
    // O app roda de dentro do APK; mapa de código não vai junto.
    sourceMap: !isProd,
    legalComments: 'none',
  },
  html: {
    template: './src/index.html',
    title: 'Farol',
    favicon: './public/favicon.svg',
    meta: {
      viewport: 'width=device-width, initial-scale=1, viewport-fit=cover',
      'color-scheme': 'dark light',
      'theme-color': '#18191b',
      referrer: 'no-referrer',
    },
    tags: isProd
      ? [
          {
            tag: 'meta',
            attrs: { 'http-equiv': 'Content-Security-Policy', content: csp },
            head: true,
            append: false,
          },
        ]
      : [],
  },
  server: {
    host: '127.0.0.1',
    port: WEB_PORT,
    strictPort: true,
  },
});
