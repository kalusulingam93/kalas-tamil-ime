// Regenerates core/engine/tests/vectors.json with an independent Bamini
// converter, so that the engine is not tested against its own assumptions.
//   npm install --no-save legacy-fonts-to-unicode@1.0.0 && node tools/gen-vectors.mjs
import { writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const lib = process.argv[2] ? pathToFileURL(process.argv[2]).href : 'legacy-fonts-to-unicode/dist/bamini.js';
const { fromUnicode } = await import(lib);

const consonants = [...'கஙசஞடணதநபமயரலவழளறனஜஷஸஹ', 'க்ஷ'];
const signs = ['', ...'ாிீுூெேைொோௌ்'];
const syllables = consonants.flatMap((c) => signs.map((s) => c + s));
const vowels = [...'அஆஇஈஉஊஎஏஐஒஓஔஃ'];
const words = `தமிழ் தட்டச்சு வணக்கம் நன்றி வெள்ளம் வெளியீடு தெளிவு ஒளி ஒலி கௌதமன் ஔவையார் கொள்கை கோயில்
பூங்கா யூகம் தூண் நூல் சூரியன் கூட்டம் மூன்று ரூபாய் டீசல் டிசம்பர் ஜூன் ஜுலை ஷேக் ஹோட்டல் ஸ்டாலின் பக்ஷி
அஃது இஃது பள்ளிக்கூடம் கல்லூரி பேராசிரியர் மொழிபெயர்ப்பு செய்தித்தாள் விளையாட்டு கணிப்பொறி விசைப்பலகை
எழுத்துரு ஞாயிறு அஞ்ஞானம் இங்ஙனம் சென்னை மதுரை திருநெல்வேலி கோயம்புத்தூர் யாழ்ப்பாணம் கொழும்பு
பொருளாதாரம் கேள்வி பதில் கைப்பேசி மின்னஞ்சல் வைகை தேனீ போட்டி பௌர்ணமி சௌந்தர்யா காரிருள் ரிஷி
அகர முதல எழுத்தெல்லாம் ஆதி பகவன் முதற்றே உலகு யாதும் ஊரே யாவரும் கேளிர் எல்லா மனிதரும் சுதந்திரமாகவே
பிறக்கின்றனர் மாநிலம் மாவட்டம் வட்டாட்சியர் பத்திரப்பதிவு நிலஅளவை வழிகாட்டி மதிப்பு கிராமம் சர்வே எண்`.split(/\s+/);

// Bamini font order to Old Typewriter: move each key, then put the signs first.
const MOVED = { n: 'b', N: 'n', o: 'H', O: 'G', b: 'o', B: 'O', G: '[g', A: '[a', T: '[t', Z: 'q', q: "'", Q: '"', '[': '$', '\\': 'Z', ']': '!',
  '`': ']', '/': '`', $: 'T', '#': 'N', '%': ':K', '^': ':L', '&': ':U', '*': ':G' };
const typewriter = (keys) => keys
  .replace(/([q[\]\\`]|f;\\)([{_])|([nNi]?)f;\\|Qc\}|Qc|([FRLZJEDGKAUYSOWT])[h}+]|[^]/g, (m, grantha, u, pre, lig) => {
    if (grantha) return (u === '{' ? '[' : '{') + (grantha === 'f;\\' ? '\\' : MOVED[grantha]);
    if (m.endsWith('f;\\')) return (MOVED[pre] ?? pre) + '\\';
    if (m === 'Qc') return 'Q';
    if (m === 'Qc}') return 'Q}';
    if (lig) return (MOVED[lig] ?? lig) + '}';
    return MOVED[m] ?? m;
  })
  .replace(/(.)([;pP])/g, '$2$1');
const vectors = [...vowels, ...syllables, ...words].map((text) => ({ keys: typewriter(fromUnicode(text)), text }));
writeFileSync(new URL('../core/engine/tests/vectors.json', import.meta.url),
  '[\n' + vectors.map((v) => '  ' + JSON.stringify(v)).join(',\n') + '\n]\n');
console.log(vectors.length, 'vectors');
