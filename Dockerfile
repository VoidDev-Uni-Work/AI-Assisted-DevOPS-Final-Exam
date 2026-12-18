FROM node:24-alpine

WORKDIR /usr/app

COPY package.json package-lock.json ./
RUN npm ci --omit=dev

COPY index.js ./

EXPOSE 4444

CMD ["node", "index.js"]
