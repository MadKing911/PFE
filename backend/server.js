const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const backendProjectRoot = path.join(__dirname, 'PFE');
const serverEntry = path.join(backendProjectRoot, 'server.js');
const prismaSchema = path.join(backendProjectRoot, 'prisma', 'schema.prisma');

function isPrismaClientInitError(error) {
  const message = (error && error.message) || '';
  return message.includes('@prisma/client did not initialize yet');
}

function generatePrismaClient() {
  const prismaCli = path.join(backendProjectRoot, 'node_modules', 'prisma', 'build', 'index.js');

  if (!fs.existsSync(prismaCli)) {
    console.error(
      'Prisma CLI was not found. Run "cd backend/PFE && npm install" first, then retry "node server.js".'
    );
    return false;
  }

  console.log('Prisma client is missing. Running prisma generate...');
  const generation = spawnSync(process.execPath, [prismaCli, 'generate', '--schema', prismaSchema], {
    cwd: backendProjectRoot,
    stdio: 'inherit',
  });

  if (generation.error) {
    console.error('Failed to run prisma generate:', generation.error.message);
    return false;
  }

  return generation.status === 0;
}

function startServer() {
  require(serverEntry);
}

function clearStartupModuleCache() {
  for (const modulePath of Object.keys(require.cache)) {
    if (
      modulePath.includes(`${path.sep}backend${path.sep}PFE${path.sep}`) ||
      modulePath.includes(`${path.sep}@prisma${path.sep}client${path.sep}`) ||
      modulePath.includes(`${path.sep}.prisma${path.sep}client${path.sep}`)
    ) {
      delete require.cache[modulePath];
    }
  }
}

try {
  startServer();
} catch (error) {
  if (isPrismaClientInitError(error) && generatePrismaClient()) {
    clearStartupModuleCache();
    try {
      startServer();
      return;
    } catch (retryError) {
      console.error(
        'Failed to start PFE server from backend root after prisma generate:',
        retryError && retryError.message ? retryError.message : retryError
      );
      process.exit(1);
    }
  }

  console.error(
    'Failed to start PFE server from backend root:',
    error && error.message ? error.message : error
  );
  process.exit(1);
}
