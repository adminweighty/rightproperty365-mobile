// Turns the website's src/lib/faq.ts into the app's assets/faq/faq.json.
// Usage: node faq-gen.js <website root> <output file>
const fs = require("fs"), path = require("path"), vm = require("vm");
const [root, out] = process.argv.slice(2);
const ts = require(path.join(root, "node_modules/typescript"));
const cache = {};
function load(rel) {
  if (cache[rel]) return cache[rel].exports;
  const file = path.join(root, "src/lib", rel + ".ts");
  const js = ts.transpileModule(fs.readFileSync(file, "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  const module = (cache[rel] = { exports: {} });
  const req = (name) => { if (!name.startsWith("@/lib/")) throw new Error("unexpected import " + name); return load(name.slice(6)); };
  vm.runInNewContext(js, { module, exports: module.exports, require: req, process: { env: {} } }, { filename: file });
  return module.exports;
}
const { faqCategories } = load("faq");
fs.writeFileSync(out, JSON.stringify({ categories: faqCategories }, null, 1) + "\n");
console.log(faqCategories.length, "categories,", faqCategories.reduce((n, c) => n + c.questions.length, 0), "questions");
