// dump_wiki.js - pulls the upgrade tables Forge needs from BG Wiki.
//
// How to use: open https://www.bg-wiki.com in a browser, open the developer console (F12),
// paste this whole file and press Enter. It downloads forge-wiki-data.json. Then run:
//   python3 tools/build_data.py forge-wiki-data.json <Windower>/res/items.lua data/upgrades.lua
// (items.lua is in Windower's resources: https://github.com/Windower/Resources)

(async () => {
  const wt = async (t) => {
    const r = await fetch('/api.php?action=query&prop=revisions&rvprop=content&rvslots=main&format=json&titles=' + encodeURIComponent(t));
    const j = await r.json();
    const p = Object.values(j.query.pages)[0];
    return p.revisions ? p.revisions[0].slots.main['*'] : 'MISSING';
  };

  // Pull every {{Template|a=b|...}} out of a page, remembering which == Job == section it was in.
  const parseTpl = (s) => {
    const heads = [];
    s.replace(/^==+\s*([^=]+?)\s*==+/gm, (m, h, off) => { heads.push([off, h]); });
    const secAt = (o) => { let h = ''; for (const [off, n] of heads) { if (off <= o) h = n; else break; } return h; };
    const res = [];
    const re = /\{\{\s*([^|{}\n]+?)\s*\n?\|/g;
    let m;
    while ((m = re.exec(s))) {
      const name = m[1].trim();
      if (/Table|Navigation|Page Header|#ifeq|color|Augment/i.test(name)) continue;
      let d = 0, j = m.index;
      for (; j < s.length; j++) {
        if (s.startsWith('{{', j)) { d++; j++; }
        else if (s.startsWith('}}', j)) { d--; j++; if (d === 0) break; }
      }
      const body = s.slice(m.index + 2, j - 1);
      const params = {};
      let dd = 0, cur = '';
      const parts = [];
      for (let k = 0; k < body.length; k++) {
        const c2 = body.substr(k, 2);
        if (c2 === '{{' || c2 === '[[') { dd++; cur += c2; k++; continue; }
        if (c2 === '}}' || c2 === ']]') { dd--; cur += c2; k++; continue; }
        if (body[k] === '|' && dd === 0) { parts.push(cur); cur = ''; continue; }
        cur += body[k];
      }
      parts.push(cur);
      parts.slice(1).forEach((p) => {
        const e = p.indexOf('=');
        if (e > 0) {
          const v = p.slice(e + 1).trim()
            .replace(/\{\{Augment\}\}/gi, '(aug)')
            .replace(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/g, '$1')
            .replace(/<br\s*\/?>/g, '; ').replace(/\n+/g, '; ').replace(/'''?/g, '');
          const k = p.slice(0, e).trim();
          if (k !== 'aug' && v) params[k] = v;
        }
      });
      res.push({ t: name, s: secAt(m.index), p: params });
      re.lastIndex = m.index + 2;
    }
    return res;
  };

  const titles = ['Category:Artifact Armor', 'Category:Artifact Armor +1', 'Category:Reforged Artifact Armor',
    'Category:Reforged Artifact Armor +1', 'Category:Reforged Artifact Armor +2', 'Category:Reforged Artifact Armor +3',
    'Category:Reforged Artifact Armor +4', 'Category:Relic Armor', 'Category:Relic Armor +1', 'Category:Relic Armor +2',
    'Category:Reforged Relic Armor', 'Category:Reforged Relic Armor +1', 'Category:Reforged Relic Armor +2',
    'Category:Reforged Relic Armor +3', 'Category:Reforged Relic Armor +4', 'Category:Empyrean Armor',
    'Category:Empyrean Armor +1', 'Category:Empyrean Armor +2', 'Category:Reforged Empyrean Armor',
    'Category:Reforged Empyrean Armor +1', 'Category:Reforged Empyrean Armor +2', 'Category:Reforged Empyrean Armor +3'];
  const out = {};
  for (const t of titles) {
    let s = await wt(t);
    const red = s.match(/^#REDIRECT\s*\[\[([^\]]+)\]\]/i);
    if (red) s = await wt(red[1]);
    out[t] = { raw: s, tpl: s === 'MISSING' ? [] : parseTpl(s).filter((x) => x.t !== 'transcludesection') };
    console.log(t, out[t].tpl.length);
  }
  const blob = new Blob([JSON.stringify(out)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'forge-wiki-data.json';
  document.body.appendChild(a);
  a.click();
})();
