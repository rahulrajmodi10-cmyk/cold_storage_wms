import { defineConfig } from "@neon/config/v1";

export default defineConfig({
  functions: {
    sync: {
      name: "Cold Storage WMS sync server",
      source: "src/sync.ts",
      env: {
        SYNC_ADMIN_USER: {
          value: process.env.SYNC_ADMIN_USER ?? "admin",
          required: true,
        },
        SYNC_ADMIN_PASSWORD: {
          value: process.env.SYNC_ADMIN_PASSWORD,
          required: true,
        },
      },
    },
  },
});
