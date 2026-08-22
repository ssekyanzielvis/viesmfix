FROM node:20-alpine as builder
WORKDIR /app

# Install dependencies
COPY package.json ./
RUN npm install

# Build the CMS
COPY . .
RUN npm run build

# Serve with Nginx
FROM nginx:alpine
COPY --from=builder /app/dist /usr/share/nginx/html
# Add custom nginx config for SPA routing if needed, default is fine for simple hosting
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
