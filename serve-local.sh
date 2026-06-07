#!/bin/bash
# Quick local server for testing order-bidding.html
# Usage: ./serve-local.sh [port]

PORT=${1:-8000}
CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "🚀 Starting local server..."
echo "   URL: http://localhost:$PORT/order-bidding.html"
echo ""
echo "⚠️  Make sure you have:"
echo "   • PHP 7.4+ installed (php -v)"
echo "   • OR Node.js + http-server (npm install -g http-server)"
echo ""

# Try PHP first (most common)
if command -v php &> /dev/null; then
  echo "📂 Using PHP built-in server on port $PORT"
  echo "   (Stop with Ctrl+C)"
  php -S localhost:$PORT
# Fallback to Node http-server
elif command -v http-server &> /dev/null; then
  echo "📂 Using http-server on port $PORT"
  echo "   (Stop with Ctrl+C)"
  http-server . -p $PORT
else
  echo "❌ Neither PHP nor http-server found."
  echo "   Install one of:"
  echo "   • PHP: https://www.php.net/downloads"
  echo "   • Node: npm install -g http-server"
  exit 1
fi
