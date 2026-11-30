#!/usr/bin/env python3
"""Build Forge's data/upgrades.lua from a BG Wiki template dump.

Usage: python3 tools/build_data.py <wiki-dump.json> <windower items.lua> <out.lua>

The dump is a JSON object keyed by wiki category page, each with a "tpl" list of
{t: template name, s: section heading (job name), p: params}. Every item name is
checked against Windower's resources so the addon can look items up by name.
"""
import json, re, sys

JOBS = ['WAR', 'MNK', 'WHM', 'BLM', 'RDM', 'THF', 'PLD', 'DRK', 'BST', 'BRD', 'RNG',
        'SAM', 'NIN', 'DRG', 'SMN', 'BLU', 'COR', 'PUP', 'DNC', 'SCH', 'GEO', 'RUN']
JOB_NAMES = ['Warrior', 'Monk', 'White Mage', 'Black Mage', 'Red Mage', 'Thief', 'Paladin',
             'Dark Knight', 'Beastmaster', 'Bard', 'Ranger', 'Samurai', 'Ninja', 'Dragoon',
             'Summoner', 'Blue Mage', 'Corsair', 'Puppetmaster', 'Dancer', 'Scholar',
             'Geomancer', 'Rune Fencer']
SEC2JOB = dict(zip(JOB_NAMES, JOBS))
SLOTS = ['head', 'body', 'hands', 'legs', 'feet']
SLOT_TITLE = ['Head', 'Body', 'Hands', 'Legs', 'Feet']
SHARD = ['Headshard', 'Torsoshard', 'Handshard', 'Legshard', 'Footshard']
VOID = ['Voidhead', 'Voidtorso', 'Voidhand', 'Voidleg', 'Voidfoot']

# ---- Windower item resolution --------------------------------------------------------------
items_by_en, items_by_name = {}, {}
def load_items(path):
    pat = re.compile(r'\[(\d+)\] = \{id=\d+,en="((?:[^"\\]|\\.)*)",ja="(?:[^"\\]|\\.)*",enl="((?:[^"\\]|\\.)*)"')
    with open(path, encoding='utf-8') as f:
        for line in f:
            m = pat.search(line)
            if not m:
                continue
            iid, en, enl = int(m.group(1)), m.group(2).replace("\\'", "'"), m.group(3).replace("\\'", "'")
            items_by_en.setdefault(en.lower(), (iid, en))
            items_by_name.setdefault(enl.lower(), (iid, en))

# Wiki spellings that differ from the game's item names.
FIXES = [("Lancer Plackart", "Lancer's Plackart"), ("Lancer Vambraces", "Lancer's Vambraces"),
         ("Etoile Shoes", "Etoile Toe Shoes"), ("Mavi Bazuband", "Mavi Bazubands"), ("Bazubandss", "Bazubands"),
         ("Charuqes", "Charuqs"), ("Pteroslaver's Brais", "Pteroslaver Brais"),
         ("Commodore Tricorne +2", "Commodore's Tricorne +2")]
ALIASES = {"Spaekona's Gloves +4": "Spae. Gloves +4", "Cobalt Mythril Sheet": "Cbl. Myth. Sheet",
           "Dark Adaman Sheet": "Drk. Adm. Sheet", "Lightweight Steel Sheet": "Lt. Steel Sheet"}
unresolved = set()
def resolve(name):
    key = ALIASES.get(name, name).lower()
    if key in items_by_en:
        return items_by_en[key]
    for k in (key, 'pair of ' + key, 'piece of ' + key, 'set of ' + key, 'square of ' + key,
              'clump of ' + key, 'chunk of ' + key, 'spool of ' + key, 'vial of ' + key,
              'sheet of ' + key, 'handful of ' + key, 'bolt of ' + key):
        if k in items_by_name:
            return items_by_name[k]
    unresolved.add(name)
    return None

def clean(s):
    s = re.sub(r'\{\{!\}\}.*$', '', s)          # "Pumm. Calligae +3{{!}}Pummeler's..."
    s = s.replace('&middot;', '/').replace('(aug)', '').strip()
    s = re.sub(r'\s+', ' ', s)
    for a, b in FIXES:
        s = s.replace(a, b)
    return s

def mat(name, qty=1, currency=False):
    name = clean(name)
    m = re.match(r'^(.*?)\s+x\s*([\d,]+)$', name)
    if m:
        name, qty = m.group(1).strip(), int(m.group(2).replace(',', ''))
    if currency:
        return {'name': name, 'qty': qty, 'currency': True}
    return {'name': name, 'qty': qty}

def mats_from_text(text):
    out = []
    for part in re.split(r';\s*', clean(text)):
        if part:
            out.append(mat(part))
    return out

# ---- Output model --------------------------------------------------------------------------
# sets[job][family] = {name=..., slots={head={tiers...}}}; each tier {name, label, ups={...}}
sets = {j: {} for j in JOBS}

def tier(name, label, obtain=None):
    t = {'name': clean(name), 'label': label, 'ups': []}
    if obtain:
        t['obtain'] = obtain
    return t

def up(to, npc, where, mats=(), note=None, currency=None, prereq=None):
    u = {'to': to, 'npc': npc, 'where': where, 'mats': list(mats)}
    if note:
        u['note'] = note
    if prereq:
        u['prereq'] = prereq
    if currency:
        u['mats'].append(currency)
    return u

def by_job(dump, page, tname):
    out = {}
    for x in dump[page]['tpl']:
        if x['t'] == tname:
            out.setdefault(SEC2JOB.get(x['s'], x['s']), []).append(x['p'])
    return out

def main(dump_path, items_path, out_path):
    load_items(items_path)
    d = json.load(open(dump_path, encoding='utf-8'))

    # ============================== ARTIFACT ==============================================
    af1 = by_job(d, 'Category:Artifact Armor +1', 'AF +1')
    af109 = by_job(d, 'Category:Reforged Artifact Armor', 'Reforged AF')
    af119 = by_job(d, 'Category:Reforged Artifact Armor +1', 'Reforged AF +1')
    af2 = by_job(d, 'Category:Reforged Artifact Armor +2', 'Reforged AF +2')
    af3 = by_job(d, 'Category:Reforged Artifact Armor +3', 'Reforged AF +3')
    af4 = by_job(d, 'Category:Reforged Artifact Armor +4', 'Reforged AF +4')
    afq = by_job(d, 'Category:Artifact Armor', 'AF Template')
    AF109_SLOT = ['Phoenix Feather', 'Malboro Fiber', 'Beetle Blood', 'Damascene Cloth', 'Oxblood']
    AF119_SLOT = ['Maliyakaleya Orb', 'Hepatizon Ingot', 'Beryllium Ingot', 'Exalted Lumber', "Sif's Macrame"]
    AF3_CARDS = [12, 15, 9, 12, 9]
    AF3_DAY2 = [
        [('Khoma Cloth', 1), ('S. Faulpie Leather', 1), ('Cyan Orb', 2)],
        [('Niobium Ingot', 1), ('Cypress Lumber', 1), ('Cyan Orb', 3)],
        [('Faulpie Leather', 3), ('Cypress Log', 1), ('Cyan Orb', 1)],
        [('Ruthenium Ingot', 1), ('Cypress Lumber', 1), ('Cyan Orb', 2)],
        [('Azure Cermet', 3), ('Khoma Thread', 1), ('Cyan Orb', 1)],
    ]
    UNITS = [20000, 30000, 15000, 25000, 10000]

    for j in JOBS:
        has_orig = j in af109
        if has_orig:
            p = af109[j][0]
            setname = p['af set name']
        else:
            setname = af119[j][0]['af set name']
        fam = {'name': setname, 'slots': {}}
        p119 = af119[j][0]
        p2 = af2[j][0]
        p3 = af3[j][0]
        quest_for = {}
        if j in afq:
            q = afq[j][0]
            for n in range(1, 8):
                piece, quest = q.get('af armor piece %d' % n), q.get('af quest %d' % n)
                if piece and quest:
                    quest_for[clean(piece)] = clean(quest)
        for i, slot in enumerate(SLOTS):
            n = i + 1
            name109 = clean(p119['af armor piece %d' % n]) if not has_orig else clean(af109[j][0]['af armor piece %d' % n])
            tiers = []
            if has_orig:
                orig = clean(af109[j][0]['af base1 %d' % n])
                t0 = tier(orig, 'Artifact', obtain='Quest: ' + quest_for[orig] if orig in quest_for else 'Artifact quest line')
                t1 = tier(clean(af109[j][0]['af base2 %d' % n]), 'Artifact +1')
                jing = af109[j][0]['af job ingredient']
                t0['ups'].append(up(3, 'Monisette', 'Port Jeuno (I-8)',
                    [mat("Rem's Tale Ch.%d" % n, 10), mat(jing), mat(AF109_SLOT[i])],
                    note='Reforge to iL109 (one game day). Needs CoP 7-5 and a chat with Sagheera.'))
                if j in af1:
                    a = af1[j][0]
                    t0['ups'].append(up(2, 'Sagheera', 'Port Jeuno (I-8)',
                        [mat('Ancient Beastcoin', int(a['af coins %d' % n])), mat(a['af apollyon']),
                         mat(a['af temenos']), mat(a['af slot ingredient %d' % n])],
                        note='Optional +1 step; not needed to reforge. Needs CoP 7-5.'))
                t1['ups'].append(up(3, 'Monisette', 'Port Jeuno (I-8)',
                    [mat("Rem's Tale Ch.%d" % n, 5), mat(jing), mat(AF109_SLOT[i])],
                    note='Reforge to iL109 (one game day).'))
                tiers += [t0, t1]
                base_index = 3
            else:
                base_index = 1
            t109 = tier(name109, 'iL109', obtain=None if has_orig else 'Adoulin job quest / Bayld commission')
            t109['ups'].append(up(base_index + 1, 'Monisette', 'Port Jeuno (I-8)',
                [mat("Rem's Tale Ch.%d" % (n + 5), 8), mat(p119['af job ingredient']), mat(AF119_SLOT[i])],
                note='Reforge to iL119 +1 (one game day).'))
            t1r = tier(name109 + ' +1', 'iL119 +1')
            t1r['ups'].append(up(base_index + 2, 'Coelestrox', 'Reisenjima',
                [mat(p2['af required item 1'], int(p2.get('af need %d' % n) or [4,5,3,4,3][i])), mat(p2.get('af job ingredient %d' % n) or p2['af job ingredient 1']),
                 mat(p2.get('af slot ingredient %d' % n) or ["Emperor Arthro's Shell", "Joyous's Moss", "Imperator's Wing", "Warblade Beak's Hide", "Abyssdiver's Feather"][i])],
                note='Omen. One game day for 10 beads, or instant for 500 beads.',
                currency={'name': 'Beads', 'qty': 10, 'currency': True}))
            t2 = tier(name109 + ' +2', '+2')
            day2 = [mat(a, b) for a, b in AF3_DAY2[i]]
            t2['ups'].append(up(base_index + 3, 'Coelestrox', 'Reisenjima',
                [mat(p3['af required item 1'], AF3_CARDS[i]), mat(p3['af job ingredient 1'])] + day2,
                note='Day 1: piece + cards + scale (200 beads). Day 2: the rest (300 beads).',
                prereq='Distorted Fragment key item needed.',
                currency={'name': 'Beads', 'qty': 500, 'currency': True}))
            t3 = tier(name109 + ' +3', '+3')
            p4 = [x for x in af4[j] if x['slot'] == SLOT_TITLE[i]][0]
            t3['ups'].append(up(base_index + 4, 'Apollyon Furnace', 'Apollyon',
                [], note='Needs the Apollyon verification key.',
                currency={'name': 'Apollyon Units', 'qty': int(p4['currency'].replace(',', '')), 'currency': True}))
            t4 = tier(clean(p4['result']), '+4')
            tiers += [t109, t1r, t2, t3, t4]
            fam['slots'][slot] = tiers
        sets[j]['af'] = fam

    # ============================== RELIC =================================================
    rel1 = by_job(d, 'Category:Relic Armor +1', 'Relic Armor +1')
    rel2 = by_job(d, 'Category:Relic Armor +2', 'Relic Armor')
    rel109 = by_job(d, 'Category:Reforged Relic Armor', 'Reforged Armor')
    rel119 = by_job(d, 'Category:Reforged Relic Armor +1', 'Reforged Relic Armor +1')
    rel4 = by_job(d, 'Category:Reforged Relic Armor +4', 'Reforged Relic Armor +4')
    relb = by_job(d, 'Category:Relic Armor', 'Relic Base')
    R119_JOB = {'WAR': "Voidwrought Plate", 'NIN': "Voidwrought Plate", 'DRG': "Voidwrought Plate",
                'MNK': "Kaggen's Cuticle", 'THF': "Kaggen's Cuticle", 'BRD': "Kaggen's Cuticle", 'COR': "Kaggen's Cuticle",
                'WHM': "Akvan's Pennon", 'BLM': "Akvan's Pennon", 'SCH': "Akvan's Pennon", 'GEO': "Akvan's Pennon",
                'RDM': "Pil's Tuille", 'PLD': "Pil's Tuille", 'DRK': "Pil's Tuille", 'BLU': "Pil's Tuille", 'SAM': "Pil's Tuille",
                'BST': "Hahava's Mail", 'SMN': "Hahava's Mail", 'PUP': "Hahava's Mail",
                'RNG': "Celaeno's Cloth", 'DNC': "Celaeno's Cloth", 'RUN': "Celaeno's Cloth"}
    R119_SLOT = ['Gabbrath Horn', 'Yggdreant Bole', 'Bztavian Stinger', 'Waktza Rostrum', 'Rockfin Tooth']
    R2_JOB = {}
    for js, v in [('WAR BST RNG', 'S. Faulpie Leather'), ('PLD DRG', 'Ruthenium Ore'), ('DRK SAM NIN RUN', 'Niobium Ore'),
                  ('WHM BRD BLU GEO', 'Khoma Thread'), ('MNK THF DNC', 'Cypress Log'), ('RDM SMN SCH', 'Cyan Coral'),
                  ('BLM COR PUP', 'Azure Leaf')]:
        for x in js.split():
            R2_JOB[x] = v
    R3_SLOT = ['Defiant Scarf', "Hades' Claw", 'Macuil Plating', 'Tartarian Soul', 'Plovid Flesh']
    DYN_ZONE = ['Dynamis - San d\'Oria [D]', 'Dynamis - Bastok [D]', 'Dynamis - Windurst [D]', 'Dynamis - Jeuno [D]', 'Dynamis - San d\'Oria [D]']

    for j in JOBS:
        p119 = rel119[j][0]
        fam = {'name': clean(p119['setname']).replace(' +1', ''), 'slots': {}}
        rb = {}
        if j in relb:
            q = relb[j][0]
            for n in range(1, 8):
                piece = q.get('relic armor piece %d' % n)
                if piece:
                    rb[clean(piece)] = clean(q.get('relic dynamis zones %d' % n, ''))
        for i, slot in enumerate(SLOTS):
            n = i + 1
            name109 = clean(p119[slot])
            tiers = []
            if j in rel109:
                r = [x for x in rel109[j] if x['slot'] == SLOT_TITLE[i]][0]
                orig = clean(r['alternatebase3'])
                p1 = clean(r['alternatebase2'])
                p2n = clean(r['alternatebase1'])
                jing, sing = r['jobingredient'], r['slotingredient']
                t0 = tier(orig, 'Relic', obtain='Dynamis drop' + (': ' + rb[orig] if rb.get(orig) else ''))
                t1 = tier(p1, 'Relic +1')
                t2 = tier(p2n, 'Relic +2')
                reforge_note = 'Reforge to iL109 (one game day). Needs CoP 3-5 and Relic Restoration with Sagheera.'
                t0['ups'].append(up(4, 'Monisette', 'Port Jeuno (I-8)',
                    mats_from_text(r['alternatechapters3']) + [mat(jing), mat(sing)], note=reforge_note))
                if j in rel1:
                    a = rel1[j][0]
                    t0['ups'].append(up(2, 'Sagheera', 'Port Jeuno (I-8)',
                        mats_from_text(a['relic required item %d' % n]) + [mat(a['relic relic -1 %d' % n]), mat(a['relic slot ingredient %d' % n])],
                        note='Optional +1 step (one game day). Not needed to reforge.'))
                rr = [x for x in rel2.get(j, []) if x.get('slot') == SLOT_TITLE[i]]
                if rr:
                    rr = rr[0]
                    def trial_mats(t):
                        m = re.search(r':\s*(.+?)\s*x\s*(\d+)', t or '')
                        return [mat(m.group(1), int(m.group(2)))] if m else []
                    t0['ups'].append(up(3, 'Magian Moogle', 'Jeuno / Magian (blue puffball)', trial_mats(rr.get('trial1')),
                        note='Optional. ' + clean(rr.get('trial1', '')).split(':')[0] + ' (Trial of the Magians).'))
                    t1['ups'].append(up(3, 'Magian Moogle', 'Jeuno / Magian (blue puffball)', trial_mats(rr.get('trial2')),
                        note='Optional. ' + clean(rr.get('trial2', '')).split(':')[0] + ' (Trial of the Magians).'))
                    aug = clean(rr.get('trial3', ''))
                else:
                    aug = ''
                t1['ups'].append(up(4, 'Monisette', 'Port Jeuno (I-8)',
                    mats_from_text(r['alternatechapters2']) + [mat(jing), mat(sing)], note=reforge_note))
                t2['ups'].append(up(4, 'Monisette', 'Port Jeuno (I-8)',
                    mats_from_text(r['chapters']) + [mat(jing), mat(sing)],
                    note=reforge_note + ' Rem\'s Tale x5 only if the +2 has its Magian augment' +
                         (' (' + aug.split(':')[0] + ')' if aug else '') + '; otherwise x10.'))
                tiers += [t0, t1, t2]
                bi = 4
            else:
                bi = 1
            t109 = tier(name109, 'iL109', obtain=None if bi > 1 else 'Adoulin job quest / Bayld commission')
            t109['ups'].append(up(bi + 1, 'Monisette', 'Port Jeuno (I-8)',
                [mat("Rem's Tale Ch.%d" % (n + 5), 8), mat(R119_JOB[j]), mat(R119_SLOT[i])],
                note='Reforge to iL119 +1 (one game day).'))
            t1r = tier(name109 + ' +1', 'iL119 +1')
            t1r['ups'].append(up(bi + 2, 'Aurix (???)', "Ru'Lude Gardens (G-8)",
                [mat('%s: %s' % (SHARD[i], j), 2), mat(R2_JOB[j]), mat(R119_SLOT[i])],
                note='Must have entered the matching Dynamis - Divergence zone on this job.'))
            t2 = tier(name109 + ' +2', '+2')
            t2['ups'].append(up(bi + 3, 'Aurix (???)', "Ru'Lude Gardens (G-8)",
                [mat('%s: %s' % (SHARD[i], j), 2), mat('%s: %s' % (VOID[i], j), 2), mat(R3_SLOT[i], 2)],
                note='Must defeat the Divergence mid-boss (or 100 wave-1 enemies) for this slot on this job.'))
            t3 = tier(name109 + ' +3', '+3')
            p4 = [x for x in rel4[j] if x['slot'] == SLOT_TITLE[i]][0]
            t3['ups'].append(up(bi + 4, 'Temenos Furnace', 'Temenos', [], note='Needs the Temenos verification key.',
                currency={'name': 'Temenos Units', 'qty': int(p4['currency'].replace(',', '')), 'currency': True}))
            t4 = tier(clean(p4['result']), '+4')
            tiers += [t109, t1r, t2, t3, t4]
            fam['slots'][slot] = tiers
        sets[j]['relic'] = fam

    # ============================== EMPYREAN ==============================================
    emp = by_job(d, 'Category:Empyrean Armor', 'Empyrean Armor')
    e1 = by_job(d, 'Category:Empyrean Armor +1', 'Empyrean Armor +1')
    e2 = by_job(d, 'Category:Empyrean Armor +2', 'Empyrean Armor +2')
    e109 = by_job(d, 'Category:Reforged Empyrean Armor', 'Reforged Empyrean Armor')
    e119 = by_job(d, 'Category:Reforged Empyrean Armor +1', 'Reforged Empyrean Armor +1')
    er2 = by_job(d, 'Category:Reforged Empyrean Armor +2', 'Reforged Empyrean Armor +2')
    er3 = by_job(d, 'Category:Reforged Empyrean Armor +3', 'Reforged Empyrean Armor +2')
    SEAL_QTY = [8, 10, 8, 8, 8]
    STONE = [('Vision', 6), ('Ardor', 9), ('Wieldance', 6), ('Balance', 6), ('Voyage', 6)]
    E_SOURCE = ['Cruor Prospector (5,000 cruor)', 'Dominion Tactician (1,500 Dominion Notes)',
                'Cruor Prospector (5,000 cruor)', 'Bastion Prefect (300 Resistance Credits)', 'Gold Sturdy Pyxis']
    for j in JOBS:
        r119 = {x['slot']: x for x in e119[j]}
        fam = {'name': None, 'slots': {}}
        for i, slot in enumerate(SLOTS):
            n = i + 1
            x119 = r119[SLOT_TITLE[i]]
            name109 = clean(x119['base'])
            tiers = []
            if j in e109:
                r = [x for x in e109[j] if x['slot'] == SLOT_TITLE[i]][0]
                ep = emp[j][0]
                fam['name'] = clean(ep['emp set name'])
                orig = clean(ep['emp base %d' % n])
                t0 = tier(orig, 'Empyrean', obtain='Abyssea: ' + clean(ep.get('emp acquired from %d' % n, '')).split('{{')[0] + ' / ' + E_SOURCE[i])
                t1 = tier(orig + ' +1', 'Empyrean +1')
                t2 = tier(orig + ' +2', 'Empyrean +2')
                seal = clean(e1[j][0]['emp seal'])
                t0['ups'].append(up(2, 'Magian Moogle', 'Abyssea / Magian (blue puffball)',
                    [mat('%s Seal: %s' % (seal, SLOT_TITLE[i]), SEAL_QTY[i])],
                    note='Trial of the Magians %s.' % clean(e1[j][0].get('emp trial +1 %d' % n, ''))))
                kind = clean(e2[j][0].get('emp seal %d' % n, 'Stone'))
                t1['ups'].append(up(4, 'Monisette', 'Port Jeuno (I-8)',
                    mats_from_text(r.get('alternatechapters1', "Rem's Tale Ch.%d x10" % n)) + [mat(r['jobingredient']), mat(r['slotingredient'])],
                    note='Reforge to iL109 (one game day). Cheaper with the +2 (x5 chapters).'))
                t1['ups'].append(up(3, 'Magian Moogle', 'Abyssea / Magian (blue puffball)',
                    [mat('%s of %s' % (kind, STONE[i][0]), STONE[i][1])],
                    note='Optional. Trial of the Magians %s.' % clean(e2[j][0].get('emp trial +2 %d' % n, ''))))
                t2['ups'].append(up(4, 'Monisette', 'Port Jeuno (I-8)',
                    mats_from_text(r['chapters']) + [mat(r['jobingredient']), mat(r['slotingredient'])],
                    note='Reforge to iL109 (one game day).'))
                tiers += [t0, t1, t2]
                bi = 4
            else:
                bi = 1
            t109 = tier(name109, 'iL109', obtain=None if bi > 1 else 'Adoulin job quest / Bayld commission')
            t109['ups'].append(up(bi + 1, 'Monisette', 'Port Jeuno (I-8)',
                mats_from_text(x119['chapters']) + mats_from_text(x119['jobingredient']) + [mat(x119['slotingredient'])],
                note='Reforge to iL119 +1 (one game day). Needs the Vagary boss for this slot.'))
            x2 = [x for x in er2[j] if x['slot'] == SLOT_TITLE[i]][0]
            x3 = [x for x in er3[j] if x['slot'] == SLOT_TITLE[i]][0]
            t1r = tier(clean(x119['result']), 'iL119 +1')
            t1r['ups'].append(up(bi + 2, 'Ruspix', 'Leafallia (H-8)', [mat(x2['item'])],
                note='Sortie. One game day. Unlocked by entering Sortie on this job.',
                currency={'name': 'Gallimaufry', 'qty': int(x2['currency'].replace(',', '')), 'currency': True}))
            t2r = tier(clean(x2['result']), '+2')
            t2r['ups'].append(up(bi + 3, 'Ruspix', 'Leafallia (H-8)', [mat(x3['item'])],
                note='Sortie. Unlocked by using a Bitzer on this job.',
                currency={'name': 'Gallimaufry', 'qty': int(x3['currency'].replace(',', '')), 'currency': True}))
            t3r = tier(clean(x3['result']), '+3')
            tiers += [t109, t1r, t2r, t3r]
            fam['slots'][slot] = tiers
        fam['name'] = clean(r119['Head']['base']).split(' ')[0]
        sets[j]['empy'] = fam

    # ---- resolve every name & emit -----------------------------------------------------
    for j in JOBS:
        for f in ('af', 'relic', 'empy'):
            for slot in SLOTS:
                for t in sets[j][f]['slots'][slot]:
                    r = resolve(t['name'])
                    if r:
                        t['id'] = r[0]
                    for u in t['ups']:
                        for m in u['mats']:
                            if not m.get('currency'):
                                rr = resolve(m['name'])
                                if rr:
                                    m['id'] = rr[0]

    # every upgrade must point forward to an existing tier
    for j in JOBS:
        for f in ('af', 'relic', 'empy'):
            for slot in SLOTS:
                ts = sets[j][f]['slots'][slot]
                for idx, t in enumerate(ts, 1):
                    for u in t['ups']:
                        assert idx < u['to'] <= len(ts), (j, f, slot, t['name'], u['to'])
                assert not ts[-1]['ups'], (j, f, slot)
    with open(out_path, 'w', encoding='utf-8') as f:
        f.write('-- Generated by tools/build_data.py from BG Wiki (bg-wiki.com) upgrade tables. Do not edit by hand.\n')
        f.write('-- Item ids resolved against Windower resources. Wiki content is CC BY-NC-SA; see README.\n')
        f.write('return ' + to_lua({'jobs': JOBS, 'sets': sets}, 0) + '\n')
    if unresolved:
        print('UNRESOLVED (%d):' % len(unresolved))
        for n in sorted(unresolved):
            print('  ', n)
    else:
        print('all names resolved')

def to_lua(v, ind):
    pad = '\t' * ind
    if isinstance(v, dict):
        keys = list(v.keys())
        order = ['name', 'id', 'qty', 'currency', 'label', 'to', 'npc', 'where', 'obtain', 'prereq', 'note', 'mats', 'ups']
        keys.sort(key=lambda k: (order.index(k) if k in order else 50, str(k)))
        simple = all(not isinstance(v[k], (dict, list)) for k in keys)
        parts = []
        for k in keys:
            kk = k if re.match(r'^[A-Za-z_]\w*$', str(k)) else '[%s]' % to_lua(k, 0)
            parts.append('%s = %s' % (kk, to_lua(v[k], ind + 1)))
        if simple:
            return '{' + ', '.join(parts) + '}'
        return '{\n' + ''.join('%s\t%s,\n' % (pad, p) for p in parts) + pad + '}'
    if isinstance(v, list):
        if not v:
            return '{}'
        if all(not isinstance(x, (dict, list)) for x in v):
            return '{' + ', '.join(to_lua(x, 0) for x in v) + '}'
        return '{\n' + ''.join('%s\t%s,\n' % (pad, to_lua(x, ind + 1)) for x in v) + pad + '}'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return str(v)
    return '"' + str(v).replace('\\', '\\\\').replace('"', '\\"') + '"'

if __name__ == '__main__':
    main(*sys.argv[1:4])
