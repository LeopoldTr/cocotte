FROM node:24-alpine
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts
COPY bc.ts ./
COPY bc ./bc
COPY scripts ./scripts
COPY data ./data
COPY menus ./menus
COPY server ./server
COPY app/assets/food-icons ./app/assets/food-icons
ENV NODE_ENV=production PORT=3000
EXPOSE 3000
USER node
HEALTHCHECK --interval=30s --timeout=5s --retries=3 CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:3000/sante || exit 1
CMD ["node", "server/main.ts"]
