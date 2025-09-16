# Multi-stage build for AINexLayer
# Stage 1: Build stage
FROM node:18-alpine AS builder

# Set working directory
WORKDIR /app

# Install system dependencies for building
RUN apk add --no-cache \
    bash \
    curl \
    git \
    python3 \
    make \
    g++ \
    && rm -rf /var/cache/apk/*

# Copy package files
COPY package*.json ./

# Install all dependencies (including dev dependencies for building)
RUN npm ci && npm cache clean --force

# Copy source code
COPY . .

# Build the application (if you have a build step)
# RUN npm run build

# Stage 2: Production stage
FROM node:18-alpine AS production

# Set working directory
WORKDIR /app

# Install runtime dependencies only
RUN apk add --no-cache \
    bash \
    curl \
    && rm -rf /var/cache/apk/*

# Create non-root user
RUN addgroup -g 1001 -S nodejs && \
    adduser -S ainexlayer -u 1001

# Copy package files
COPY package*.json ./

# Install production dependencies only
RUN npm ci --only=production && npm cache clean --force

# Copy application code from builder stage
COPY --from=builder --chown=ainexlayer:nodejs /app/server ./server
COPY --from=builder --chown=ainexlayer:nodejs /app/collector ./collector

# Create necessary directories with proper permissions
RUN mkdir -p /app/server/storage \
    /app/server/keys \
    /app/collector/hotdir \
    /app/collector/outputs && \
    chown -R ainexlayer:nodejs /app && \
    chmod -R 755 /app

# Switch to non-root user
USER ainexlayer

# Expose port
EXPOSE 3000

# Create healthcheck script
RUN echo '#!/bin/bash\n\
curl -f http://localhost:3000/health || exit 1' > /usr/local/bin/docker-healthcheck.sh && \
    chmod +x /usr/local/bin/docker-healthcheck.sh

# Set environment variables
ENV NODE_ENV=production
ENV AINEXLAYER_RUNTIME=docker

# Health check
HEALTHCHECK --interval=1m --timeout=10s --start-period=1m --retries=3 \
    CMD ["/usr/local/bin/docker-healthcheck.sh"]

# Start the application
CMD ["npm", "start"]
