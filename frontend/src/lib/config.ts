/**
 * Endereço do servidor do Farol, definido na hora de montar o app. Quem usa não
 * digita servidor nenhum; um convite também não consegue apontar para outro.
 */
export const SERVIDOR: string = process.env.PUBLIC_API_URL ?? '';
