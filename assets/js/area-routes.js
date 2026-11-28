const RAW_AUTHORITIES = [
  { code: 'TM-PYAO', slug: 'tm-phayao', shortName: 'ทม.พะเยา', dataName: 'เทศบาลเมืองพะเยา', district: 'เมืองพะเยา' },
  { code: 'TT-MKA', slug: 'tt-mae-ka', shortName: 'ทต.แม่กา', dataName: 'เทศบาลตำบลแม่กา', district: 'เมืองพะเยา' },
  { code: 'OBT-MNR', slug: 'obt-mae-na-ruea', shortName: 'อบต.แม่นาเรือ', dataName: 'อบต.แม่นาเรือ', district: 'เมืองพะเยา' },
  { code: 'OBT-MSAI', slug: 'obt-mae-sai', shortName: 'อบต.แม่ใส', dataName: 'อบต.แม่ใส', district: 'เมืองพะเยา' },
  { code: 'OBT-BTUN', slug: 'obt-ban-tun', shortName: 'อบต.บ้านตุ่น', dataName: 'อบต.บ้านตุ่น', district: 'เมืองพะเยา' },
  { code: 'TT-BSANG', slug: 'tt-ban-sang', shortName: 'ทต.บ้านสาง', dataName: 'เทศบาลตำบลบ้านสาง', district: 'เมืองพะเยา' },
  { code: 'TT-SPM', slug: 'tt-san-pa-muang', shortName: 'ทต.สันป่าม่วง', dataName: 'เทศบาลตำบลสันป่าม่วง', district: 'เมืองพะเยา' },
  { code: 'TT-BTOM', slug: 'tt-ban-tom', shortName: 'ทต.บ้านต๋อม', dataName: 'เทศบาลตำบลบ้านต๋อม', district: 'เมืองพะเยา' },
  { code: 'TT-BTAM', slug: 'tt-ban-tam', shortName: 'ทต.บ้านต๊ำ', dataName: 'เทศบาลตำบลบ้านต๊ำ', district: 'เมืองพะเยา' },
  { code: 'TT-TCP', slug: 'tt-tha-cham-pi', shortName: 'ทต.ท่าจำปี', dataName: 'เทศบาลตำบลท่าจำปี', district: 'เมืองพะเยา' },
  { code: 'TT-MPUEM', slug: 'tt-mae-puem', shortName: 'ทต.แม่ปืม', dataName: 'เทศบาลตำบลแม่ปืม', district: 'เมืองพะเยา' },
  { code: 'TT-BMAI', slug: 'tt-ban-mai', shortName: 'ทต.บ้านใหม่', dataName: 'เทศบาลตำบลบ้านใหม่', district: 'เมืองพะเยา' },
  { code: 'TT-MCHAI', slug: 'tt-mae-chai', shortName: 'ทต.แม่ใจ', dataName: 'เทศบาลตำบลแม่ใจ', district: 'แม่ใจ' },
  { code: 'TT-RCP', slug: 'tt-ruam-chai-phatthana', shortName: 'ทต.รวมใจพัฒนา', dataName: 'เทศบาลตำบลรวมใจพัฒนา', district: 'แม่ใจ' },
  { code: 'TT-STHOI', slug: 'tt-si-thoi', shortName: 'ทต.ศรีถ้อย', dataName: 'เทศบาลตำบลศรีถ้อย', district: 'แม่ใจ' },
  { code: 'OBT-MSUK', slug: 'obt-mae-suk', shortName: 'อบต.แม่สุก', dataName: 'อบต.แม่สุก', district: 'แม่ใจ' },
  { code: 'TT-PFAEK', slug: 'tt-pa-faek', shortName: 'ทต.ป่าแฝก', dataName: 'เทศบาลตำบลป่าแฝก', district: 'แม่ใจ' },
  { code: 'TT-BLAO', slug: 'tt-ban-lao', shortName: 'ทต.บ้านเหล่า', dataName: 'เทศบาลตำบลบ้านเหล่า', district: 'แม่ใจ' },
  { code: 'TT-CRAT', slug: 'tt-charoen-rat', shortName: 'ทต.เจริญราษฎร์', dataName: 'เทศบาลตำบลเจริญราษฎร์', district: 'แม่ใจ' },
  { code: 'TM-DKTAI', slug: 'tm-dok-kham-tai', shortName: 'ทม.ดอกคำใต้', dataName: 'เทศบาลเมืองดอกคำใต้', district: 'ดอกคำใต้' },
  { code: 'OBT-KWIANG', slug: 'obt-khue-wiang', shortName: 'อบต.คือเวียง', dataName: 'อบต.คือเวียง', district: 'ดอกคำใต้' },
  { code: 'OBT-BPIN', slug: 'obt-ban-pin', shortName: 'อบต.บ้านปิน', dataName: 'อบต.บ้านปิน', district: 'ดอกคำใต้' },
  { code: 'OBT-DKTAI', slug: 'obt-dok-kham-tai', shortName: 'อบต.ดอกคำใต้', dataName: 'อบต.ดอกคำใต้', district: 'ดอกคำใต้' },
  { code: 'OBT-CPWAI', slug: 'obt-cham-pa-wai', shortName: 'อบต.จำป่าหวาย', dataName: 'อบต.จำป่าหวาย', district: 'เมืองพะเยา' },
  { code: 'TT-BTHAM', slug: 'tt-ban-tham', shortName: 'ทต.บ้านถ้ำ', dataName: 'เทศบาลตำบลบ้านถ้ำ', district: 'ดอกคำใต้' },
  { code: 'OBT-DSC', slug: 'obt-don-si-chum', shortName: 'อบต.ดอนศรีชุม', dataName: 'อบต.ดอนศรีชุม', district: 'ดอกคำใต้' },
  { code: 'OBT-SKONG', slug: 'obt-san-khong', shortName: 'อบต.สันโค้ง', dataName: 'อบต.สันโค้ง', district: 'ดอกคำใต้' },
  { code: 'OBT-MING', slug: 'obt-mae-ing', shortName: 'อบต.แม่อิง', dataName: 'อบต.แม่อิง', district: 'ภูกามยาว' },
  { code: 'TT-DCHEN', slug: 'tt-dong-chen', shortName: 'ทต.ดงเจน', dataName: 'เทศบาลตำบลดงเจน', district: 'ภูกามยาว' }
];

const RAW_DISTRICTS = [
  { code: 'MPYAO', slug: 'mueang-phayao', district: 'เมืองพะเยา' },
  { code: 'MCHAI', slug: 'mae-chai', district: 'แม่ใจ' },
  { code: 'DKTAI', slug: 'dok-kham-tai', district: 'ดอกคำใต้' },
  { code: 'PKYAO', slug: 'phu-kam-yao', district: 'ภูกามยาว' }
];

export const AREA_AUTHORITIES = Object.freeze(RAW_AUTHORITIES.map(item => Object.freeze({ ...item })));
export const AREA_DISTRICTS = Object.freeze(RAW_DISTRICTS.map(item => Object.freeze({ ...item })));

const SLUG_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const AUTH_SLUG_RE = /^(?:tm|tt|obt)-[a-z0-9]+(?:-[a-z0-9]+)*$/;

export function validateAreaMaster() {
  if (!Array.isArray(AREA_AUTHORITIES) || AREA_AUTHORITIES.length !== 29) return false;
  if (!Array.isArray(AREA_DISTRICTS) || AREA_DISTRICTS.length !== 4) return false;

  const codes = new Set();
  const slugs = new Set();
  const districtCounts = new Map();

  for (const d of AREA_DISTRICTS) {
    if (!d || typeof d.code !== 'string' || !d.code || typeof d.slug !== 'string' || !SLUG_RE.test(d.slug) || typeof d.district !== 'string' || !d.district) {
      return false;
    }
    if (codes.has(d.code) || slugs.has(d.slug) || districtCounts.has(d.district)) return false;
    codes.add(d.code);
    slugs.add(d.slug);
    districtCounts.set(d.district, 0);
  }

  for (const a of AREA_AUTHORITIES) {
    if (
      !a ||
      typeof a.code !== 'string' || !a.code ||
      typeof a.slug !== 'string' || !SLUG_RE.test(a.slug) || !AUTH_SLUG_RE.test(a.slug) ||
      typeof a.shortName !== 'string' || !a.shortName ||
      typeof a.dataName !== 'string' || !a.dataName ||
      typeof a.district !== 'string' || !districtCounts.has(a.district)
    ) {
      return false;
    }
    if (codes.has(a.code) || slugs.has(a.slug)) return false;
    codes.add(a.code);
    slugs.add(a.slug);
    districtCounts.set(a.district, districtCounts.get(a.district) + 1);
  }

  for (const count of districtCounts.values()) {
    if (count < 1) return false;
  }
  return true;
}

export function resolveAreaRoute(pathname) {
  const p = typeof pathname === 'string' ? pathname : '';
  if (!p.startsWith('/authority') && !p.startsWith('/district')) {
    return { kind: 'root' };
  }
  if (!validateAreaMaster()) {
    return { kind: 'invalid' };
  }
  const match = /^\/(authority|district)\/([a-z0-9-]+)\/?$/.exec(p);
  if (!match) {
    return { kind: 'invalid' };
  }
  const [, kind, slug] = match;
  if (kind === 'authority') {
    const authority = AREA_AUTHORITIES.find(item => item.slug === slug);
    if (!authority) return { kind: 'invalid' };
    return {
      kind: 'authority',
      code: authority.code,
      slug: authority.slug,
      shortName: authority.shortName,
      district: authority.district,
      label: `${authority.shortName} · อ.${authority.district}`,
      dataNames: [authority.dataName]
    };
  }
  const district = AREA_DISTRICTS.find(item => item.slug === slug);
  if (!district) return { kind: 'invalid' };
  const dataNames = AREA_AUTHORITIES
    .filter(item => item.district === district.district)
    .map(item => item.dataName);
  return {
    kind: 'district',
    code: district.code,
    slug: district.slug,
    district: district.district,
    label: `อำเภอ${district.district}`,
    dataNames
  };
}

export function scopeDatasetToArea(raw, dataNames) {
  const source = raw && typeof raw === 'object' ? raw : {};
  const allowed = new Set(Array.isArray(dataNames) ? dataNames : []);
  const villages = Array.isArray(source.villages)
    ? source.villages.filter(v => v && allowed.has(v.local_authority))
    : [];
  const villageIds = new Set(
    villages.map(v => String(v.village_id ?? '').trim()).filter(Boolean)
  );
  const waterSystems = Array.isArray(source.waterSystems)
    ? source.waterSystems.filter(s => s && villageIds.has(String(s.village_id ?? '').trim()))
    : [];
  const waterSources = Array.isArray(source.waterSources)
    ? source.waterSources.filter(s => s && villageIds.has(String(s.village_id ?? '').trim()))
    : [];
  return {
    ...source,
    villages,
    waterSystems,
    waterSources
  };
}
