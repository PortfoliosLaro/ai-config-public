'use strict';

const fs = require('node:fs');

const routes = [
  {
    name: 'Context7',
    matches: [
      /\bcontext7\b/i,
      /\b(?:latest|current|official|up-to-date)\s+(?:documentation|docs|api reference)\b/i,
      /\b(?:release notes|latest version|current version|api reference)\b/i,
      /\b(?:documentación oficial|documentación actualizada|documentación vigente|versión actual|referencia de api)\b/i,
    ],
    hint: 'For current library, framework, SDK, API, or CLI behavior, use Context7 and ground the answer in its retrieved documentation.',
  },
  {
    name: 'Serena',
    matches: [
      /\bserena\b/i,
      /\b(?:find|locate)\s+(?:a\s+)?(?:symbol|declaration|references?)\b/i,
      /\b(?:codebase|repository|repo|workspace|código|codigo|repositorio).{0,100}\b(?:analy[sz]e|implement|refactor|fix|debug|trace|corrige|depura|implementa|refactoriza|analiza)\b/i,
      /\b(?:analy[sz]e|implement|refactor|fix|debug|trace|corrige|depura|implementa|refactoriza|analiza).{0,100}\b(?:codebase|repository|repo|workspace|código|codigo|repositorio)\b/i,
    ],
    hint: 'For project-aware code navigation, references, or diagnostics, use Serena and activate the current project first.',
  },
  {
    name: 'Chrome DevTools',
    matches: [
      /\b(?:chrome devtools|devtools|browser console|network tab|network requests|browser automation|lighthouse|core web vitals|lcp)\b/i,
      /\b(?:consola del navegador|solicitudes de red|depurar la página|depurar la pagina|inspeccionar el navegador)\b/i,
    ],
    hint: 'For live browser interaction, console/network inspection, or web performance debugging, use Chrome DevTools; static source inspection alone does not need it.',
  },
];

function fail(message) {
  process.stderr.write(`mcp-context-router: ${message}\n`);
  process.exit(2);
}

const input = fs.readFileSync(0, 'utf8');
if (!input.trim()) {
  fail('received empty hook input');
}

let event;
try {
  event = JSON.parse(input);
} catch (error) {
  fail(`invalid JSON input: ${error.message}`);
}

if (typeof event.prompt !== 'string' || typeof event.transformedPrompt !== 'string') {
  fail('expected string fields "prompt" and "transformedPrompt"');
}

const selectedRoutes = routes
  .filter((route) => route.matches.some((pattern) => pattern.test(event.prompt)))
  .slice(0, 2);

if (selectedRoutes.length === 0) {
  process.stdout.write('{}');
} else {
  const routingContext = selectedRoutes
    .map((route) => `[MCP routing hint: ${route.name}] ${route.hint}`)
    .join('\n');

  process.stdout.write(JSON.stringify({
    modifiedTransformedPrompt: `${event.transformedPrompt}\n\n${routingContext}`,
  }));
}
