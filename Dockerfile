# Multi-stage build for AINexLayer application
FROM node:18-alpine AS base

# Install system dependencies
RUN apk add --no-cache \
    bash \
    curl \
    git \
    python3 \
    make \
    g++ \
    sqlite \
    && rm -rf /var/cache/apk/*

# Set working directory
WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm ci --only=production && npm cache clean --force

# Build stage
FROM base AS builder

# Install all dependencies including dev dependencies
RUN npm ci

# Copy source code
COPY . .

# Build the application
RUN npm run build || echo "No build script found, skipping build step"

# Production stage
FROM node:18-alpine AS production

# Install runtime dependencies
RUN apk add --no-cache \
    bash \
    curl \
    sqlite \
    && rm -rf /var/cache/apk/*

# Create non-root user
RUN addgroup -g 1001 -S nodejs && \
    adduser -S ainexlayer -u 1001

# Set working directory
WORKDIR /app

# Copy built application from builder stage
COPY --from=builder --chown=ainexlayer:nodejs /app/node_modules ./node_modules
COPY --from=builder --chown=ainexlayer:nodejs /app/package*.json ./
COPY --from=builder --chown=ainexlayer:nodejs /app/server ./server
COPY --from=builder --chown=ainexlayer:nodejs /app/collector ./collector

# Create necessary directories
RUN mkdir -p /app/server/storage \
    /app/server/keys \
    /app/collector/hotdir \
    /app/collector/outputs \
    /usr/local/bin

# Create healthcheck script
RUN echo '#!/bin/bash\n\
curl -f http://localhost:3000/health || exit 1' > /usr/local/bin/docker-healthcheck.sh && \
    chmod +x /usr/local/bin/docker-healthcheck.sh

# Set permissions
RUN chown -R ainexlayer:nodejs /app && \
    chmod -R 755 /app

# Switch to non-root user
USER ainexlayer

# Expose port
EXPOSE 3000

# Set environment variables
ENV NODE_ENV=production
ENV AINEXLAYER_RUNTIME=docker

# Health check
HEALTHCHECK --interval=1m --timeout=10s --start-period=1m --retries=3 \
    CMD ["/bin/bash", "/usr/local/bin/docker-healthcheck.sh"]

# Start the application
CMD ["node", "server/index.js"]
