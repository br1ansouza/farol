import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';

import '@/styles/global.css';
import { Avisos } from '@/components/Avisos';

import { App } from './App';

const container = document.getElementById('root');

if (container) {
  createRoot(container).render(
    <StrictMode>
      <Avisos>
        <App />
      </Avisos>
    </StrictMode>,
  );
}
