// Bundles everything into one offline HTML file: dist/afterhours-garage.html
import { build, context } from 'esbuild'; import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url';
const here = path.dirname(fileURLToPath(import.meta.url)), fonts = path.join(here, '../../assets/fonts');
const r = await build({ entryPoints: [path.join(here, 'src/main.js')], bundle: true, minify: true, write: false, format: 'iife', target: ['es2022'], loader: { '.glb': 'binary' }, legalComments: 'none', logLevel: 'warning', metafile: true });
const js = r.outputFiles[0].text.replace(/<\/script/gi, '<\\/script'), css = fs.readFileSync(path.join(here, 'src/style.css'), 'utf8'), html = fs.readFileSync(path.join(here, 'src/index.html'), 'utf8');
const notice = `<!--\nAfterhours Garage. Contains three.js:\n${fs.readFileSync(path.join(here, 'node_modules/three/LICENSE'), 'utf8').trim()}\n\nBarlow Condensed: Copyright 2017 The Barlow Project Authors, SIL Open Font License 1.1, openfontlicense.org\n-->`;
const face = (f, w) => `@font-face{font-family:"Barlow Condensed";font-weight:${w};src:url(data:font/ttf;base64,${fs.readFileSync(path.join(fonts, f)).toString('base64')})}`;
const out = html.replace('</body>', () => notice + '</body>').replace('/*CSS*/', () => face('BarlowCondensed-Medium.ttf', 500) + face('BarlowCondensed-SemiBold.ttf', 600) + css).replace('/*JS*/', () => js);
fs.mkdirSync(path.join(here, 'dist'), { recursive: true }); fs.writeFileSync(path.join(here, 'dist/afterhours-garage.html'), out); console.log('dist/afterhours-garage.html', (out.length / 1e6).toFixed(2), 'MB');
