import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    singleThread: true,
    environment: 'node',
    testTimeout: 30000,
  },
});
