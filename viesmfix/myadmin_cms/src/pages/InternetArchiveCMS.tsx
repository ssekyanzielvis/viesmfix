import React, { useState, useEffect, useCallback } from 'react';
import {
  Globe,
  Search,
  ShieldCheck,
  ShieldAlert,
  Film,
  Play,
  CheckCircle2,
  XCircle,
  Sparkles,
  CloudUpload,
  RefreshCw,
  ExternalLink,
  Clock,
  HardDrive,
  AlertTriangle,
  SlidersHorizontal,
  ChevronLeft,
  ChevronRight,
  Layers,
  X,
} from 'lucide-react';
import { api } from '@/lib/api';
import { MultimediaExpansionSuite } from '@/components/MultimediaExpansionSuite';

interface IAVideoFile {
  filename: string;
  format: string;
  size_bytes: number;
  duration_seconds: number;
  width?: number;
  height?: number;
  is_Full_Feature_Candidate?: boolean;
  is_full_movie_candidate?: boolean;
  is_supplementary?: boolean;
  is_trailer_or_sample?: boolean;
  playback_url?: string;
  stream_url?: string;
}

interface IARightsMetadata {
  ia_identifier: string;
  source_url: string;
  copyright_statement?: string;
  license_url?: string;
  rights_holder?: string;
  commercial_use_permitted: boolean;
  redistribution_permitted: boolean;
  geographic_restrictions?: string;
  geo_restrictions?: string[];
  verification_status: string;
  admin_approved: boolean;
  verified_by?: string;
  verified_at?: string;
  notes?: string;
}

interface IAMovieItem {
  identifier: string;
  title: string;
  description?: string;
  year?: number;
  director?: string;
  creator?: string;
  runtime_minutes?: number;
  collection: string[];
  thumbnail_url: string;
  source_url?: string;
  source_page_url?: string;
  primary_stream_url?: string;
  primary_filename?: string;
  primary_format?: string;
  preferred_file?: IAVideoFile;
  video_files: IAVideoFile[];
  rights: IARightsMetadata;
  already_imported?: boolean;
  existing_import?: any;
  linked_movie_id?: number;
}

interface TMDBMatchCandidate {
  tmdb_id?: number;
  tmdb_title?: string;
  matched_title?: string;
  tmdb_release_year?: number;
  matched_year?: number;
  tmdb_director?: string;
  matched_director?: string;
  tmdb_runtime_minutes?: number;
  matched_runtime?: number;
  confidence_score: number;
  match_reasons: string[];
  requires_admin_confirmation: boolean;
  tmdb_poster_path?: string;
  poster_path?: string;
  backdrop_path?: string;
  overview?: string;
}

const COLLECTIONS = [
  { id: 'feature_films', label: 'Feature Films' },
  { id: 'SciFi_Horror', label: 'Sci-Fi & Horror' },
  { id: 'comedy_films', label: 'Comedy Films' },
  { id: 'film_noir', label: 'Film Noir' },
  { id: 'classic_tv', label: 'Classic Cinema & TV' },
  { id: 'all', label: 'All Movie Archives' },
];

function formatBytes(bytes: number): string {
  if (!bytes || bytes <= 0) return 'Unknown size';
  const mb = bytes / (1024 * 1024);
  if (mb >= 1024) {
    return `${(mb / 1024).toFixed(2)} GB`;
  }
  return `${mb.toFixed(1)} MB`;
}

function formatDuration(seconds: number): string {
  if (!seconds || seconds <= 0) return 'Unknown length';
  const mins = Math.round(seconds / 60);
  const hrs = Math.floor(mins / 60);
  const rem = mins % 60;
  return hrs > 0 ? `${hrs}h ${rem}m` : `${mins}m`;
}

const IA_IMPORTS_STORAGE_KEY = 'viesmfix_ia_imports_v1';

const DEFAULT_VERIFIED_IA_IMPORTS: any[] = [
  {
    ia_identifier: 'night_of_the_living_dead',
    movie_id: 10331,
    title: 'Night of the Living Dead',
    ia_title: 'Night of the Living Dead',
    year: 1968,
    ia_year: 1968,
    director: 'George A. Romero',
    ia_director: 'George A. Romero',
    runtime_minutes: 96,
    duration_seconds: 96 * 60,
    size_bytes: 580 * 1024 * 1024,
    description:
      'A ragtag group of Pennsylvanians barricade themselves in an old farmhouse to remain safe from a bloodthirsty, flesh-eating breed of monsters.',
    selected_filename: 'night_of_the_living_dead.mp4',
    playback_url: 'https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead.mp4',
    video_format: 'mp4',
    thumbnail_url: 'https://archive.org/services/img/night_of_the_living_dead',
    source_url: 'https://archive.org/details/night_of_the_living_dead',
    collections: ['feature_films', 'SciFi_Horror'],
    verification_status: 'approved',
    admin_approved: true,
    is_published: true,
    stream_Reachable: true,
    rights: {
      ia_identifier: 'night_of_the_living_dead',
      source_url: 'https://archive.org/details/night_of_the_living_dead',
      copyright_statement: 'Public Domain Mark 1.0',
      license_url: 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: 'Public Domain',
      commercial_use_permitted: true,
      redistribution_permitted: true,
      verification_status: 'approved',
      admin_approved: true,
    },
    tmdb_match: { tmdb_id: 10331, confidence_score: 100.0, requires_admin_confirmation: false },
  },
  {
    ia_identifier: 'Charade1963',
    movie_id: 4808,
    title: 'Charade',
    ia_title: 'Charade',
    year: 1963,
    ia_year: 1963,
    director: 'Stanley Donen',
    ia_director: 'Stanley Donen',
    runtime_minutes: 113,
    duration_seconds: 113 * 60,
    size_bytes: 720 * 1024 * 1024,
    description:
      'After Regina Lampert falls for the dashing Peter Joshua on a skiing holiday in the French Alps, she discovers upon her return to Paris that her husband has been murdered.',
    selected_filename: 'Charade1963.mp4',
    playback_url: 'https://archive.org/download/Charade1963/Charade1963.mp4',
    video_format: 'mp4',
    thumbnail_url: 'https://archive.org/services/img/Charade1963',
    source_url: 'https://archive.org/details/Charade1963',
    collections: ['feature_films', 'comedy_films'],
    verification_status: 'approved',
    admin_approved: true,
    is_published: true,
    stream_Reachable: true,
    rights: {
      ia_identifier: 'Charade1963',
      source_url: 'https://archive.org/details/Charade1963',
      copyright_statement: 'Public Domain Mark 1.0',
      license_url: 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: 'Public Domain',
      commercial_use_permitted: true,
      redistribution_permitted: true,
      verification_status: 'approved',
      admin_approved: true,
    },
    tmdb_match: { tmdb_id: 4808, confidence_score: 100.0, requires_admin_confirmation: false },
  },
  {
    ia_identifier: 'his_girl_friday',
    movie_id: 3085,
    title: 'His Girl Friday',
    ia_title: 'His Girl Friday',
    year: 1940,
    ia_year: 1940,
    director: 'Howard Hawks',
    ia_director: 'Howard Hawks',
    runtime_minutes: 92,
    duration_seconds: 92 * 60,
    size_bytes: 540 * 1024 * 1024,
    description:
      'Walter Burns is an investigative reporter and former husband of Hildy Johnson, who is about to remarry and leave the newspaper business.',
    selected_filename: 'his_girl_friday.mp4',
    playback_url: 'https://archive.org/download/his_girl_friday/his_girl_friday.mp4',
    video_format: 'mp4',
    thumbnail_url: 'https://archive.org/services/img/his_girl_friday',
    source_url: 'https://archive.org/details/his_girl_friday',
    collections: ['feature_films', 'comedy_films'],
    verification_status: 'approved',
    admin_approved: true,
    is_published: true,
    stream_Reachable: true,
    rights: {
      ia_identifier: 'his_girl_friday',
      source_url: 'https://archive.org/details/his_girl_friday',
      copyright_statement: 'Public Domain Mark 1.0',
      license_url: 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: 'Public Domain',
      commercial_use_permitted: true,
      redistribution_permitted: true,
      verification_status: 'approved',
      admin_approved: true,
    },
    tmdb_match: { tmdb_id: 3085, confidence_score: 100.0, requires_admin_confirmation: false },
  },
  {
    ia_identifier: 'house_on_haunted_hill_ipod',
    movie_id: 15856,
    title: 'House on Haunted Hill',
    ia_title: 'House on Haunted Hill',
    year: 1959,
    ia_year: 1959,
    director: 'William Castle',
    ia_director: 'William Castle',
    runtime_minutes: 75,
    duration_seconds: 75 * 60,
    size_bytes: 460 * 1024 * 1024,
    description:
      'Eccentric millionaire Frederick Loren invites five strangers to a haunted house party, offering $10,000 to anyone who can survive the night.',
    selected_filename: 'house_on_haunted_hill.mp4',
    playback_url: 'https://archive.org/download/house_on_haunted_hill_ipod/house_on_haunted_hill.mp4',
    video_format: 'mp4',
    thumbnail_url: 'https://archive.org/services/img/house_on_haunted_hill_ipod',
    source_url: 'https://archive.org/details/house_on_haunted_hill_ipod',
    collections: ['feature_films', 'SciFi_Horror'],
    verification_status: 'approved',
    admin_approved: true,
    is_published: true,
    stream_Reachable: true,
    rights: {
      ia_identifier: 'house_on_haunted_hill_ipod',
      source_url: 'https://archive.org/details/house_on_haunted_hill_ipod',
      copyright_statement: 'Public Domain Mark 1.0',
      license_url: 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: 'Public Domain',
      commercial_use_permitted: true,
      redistribution_permitted: true,
      verification_status: 'approved',
      admin_approved: true,
    },
    tmdb_match: { tmdb_id: 15856, confidence_score: 100.0, requires_admin_confirmation: false },
  },
  {
    ia_identifier: 'TheLittleShopOfHorrors1960',
    movie_id: 26670,
    title: 'The Little Shop of Horrors',
    ia_title: 'The Little Shop of Horrors',
    year: 1960,
    ia_year: 1960,
    director: 'Roger Corman',
    ia_director: 'Roger Corman',
    runtime_minutes: 72,
    duration_seconds: 72 * 60,
    size_bytes: 430 * 1024 * 1024,
    description:
      'Seymour Krelborn is a nerdy Skid Row floral assistant who cultivates a bizarre plant that feeds on human blood.',
    selected_filename: 'TheLittleShopOfHorrors1960.mp4',
    playback_url: 'https://archive.org/download/TheLittleShopOfHorrors1960/TheLittleShopOfHorrors1960.mp4',
    video_format: 'mp4',
    thumbnail_url: 'https://archive.org/services/img/TheLittleShopOfHorrors1960',
    source_url: 'https://archive.org/details/TheLittleShopOfHorrors1960',
    collections: ['feature_films', 'comedy_films', 'SciFi_Horror'],
    verification_status: 'approved',
    admin_approved: true,
    is_published: true,
    stream_Reachable: true,
    rights: {
      ia_identifier: 'TheLittleShopOfHorrors1960',
      source_url: 'https://archive.org/details/TheLittleShopOfHorrors1960',
      copyright_statement: 'Public Domain Mark 1.0',
      license_url: 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: 'Public Domain',
      commercial_use_permitted: true,
      redistribution_permitted: true,
      verification_status: 'approved',
      admin_approved: true,
    },
    tmdb_match: { tmdb_id: 26670, confidence_score: 100.0, requires_admin_confirmation: false },
  },
  {
    ia_identifier: 'Plan_9_from_Outer_Space_1959',
    movie_id: 10513,
    title: 'Plan 9 from Outer Space',
    ia_title: 'Plan 9 from Outer Space',
    year: 1957,
    ia_year: 1957,
    director: 'Ed Wood',
    ia_director: 'Ed Wood',
    runtime_minutes: 79,
    duration_seconds: 79 * 60,
    size_bytes: 490 * 1024 * 1024,
    description:
      'Extraterrestrials resurrect dead humans as zombies and vampires to stop humanity from creating the Solaranite, a sun-driven bomb.',
    selected_filename: 'Plan_9_from_Outer_Space_1959.mp4',
    playback_url: 'https://archive.org/download/Plan_9_from_Outer_Space_1959/Plan_9_from_Outer_Space_1959.mp4',
    video_format: 'mp4',
    thumbnail_url: 'https://archive.org/services/img/Plan_9_from_Outer_Space_1959',
    source_url: 'https://archive.org/details/Plan_9_from_Outer_Space_1959',
    collections: ['feature_films', 'SciFi_Horror'],
    verification_status: 'approved',
    admin_approved: true,
    is_published: true,
    stream_Reachable: true,
    rights: {
      ia_identifier: 'Plan_9_from_Outer_Space_1959',
      source_url: 'https://archive.org/details/Plan_9_from_Outer_Space_1959',
      copyright_statement: 'Public Domain Mark 1.0',
      license_url: 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: 'Public Domain',
      commercial_use_permitted: true,
      redistribution_permitted: true,
      verification_status: 'approved',
      admin_approved: true,
    },
    tmdb_match: { tmdb_id: 10513, confidence_score: 100.0, requires_admin_confirmation: false },
  },
];

function getLocalImports(): any[] {
  try {
    const raw = localStorage.getItem(IA_IMPORTS_STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed) && parsed.length > 0) {
        return parsed;
      }
    }
    localStorage.setItem(IA_IMPORTS_STORAGE_KEY, JSON.stringify(DEFAULT_VERIFIED_IA_IMPORTS));
  } catch {
    // ignore storage errors
  }
  return DEFAULT_VERIFIED_IA_IMPORTS.map((r) => ({ ...r }));
}

function saveLocalImports(records: any[]): void {
  try {
    localStorage.setItem(IA_IMPORTS_STORAGE_KEY, JSON.stringify(records));
  } catch {
    // ignore storage errors
  }
}

function upsertLocalImport(record: any): any[] {
  const existing = getLocalImports();
  const idx = existing.findIndex((r) => r.ia_identifier === record.ia_identifier);
  const next =
    idx >= 0
      ? existing.map((r, i) => (i === idx ? { ...r, ...record } : r))
      : [record, ...existing];
  saveLocalImports(next);
  return next;
}

function computeSummaryFromImports(records: any[]) {
  return {
    total_imports: records.length,
    pending_verification: records.filter(
      (r) => (r.verification_status || r.rights?.verification_status) === 'pending_verification'
    ).length,
    approved: records.filter(
      (r) => (r.verification_status || r.rights?.verification_status) === 'approved'
    ).length,
    rejected: records.filter(
      (r) => (r.verification_status || r.rights?.verification_status) === 'rejected'
    ).length,
    published: records.filter((r) => Boolean(r.is_published)).length,
  };
}

function mapImportRecordToMovieItem(rec: any, defaultCollection = 'feature_films'): IAMovieItem {
  const vf: IAVideoFile = {
    filename: rec.selected_filename || `${rec.ia_identifier}.mp4`,
    format: rec.video_format || 'MPEG4',
    size_bytes: rec.size_bytes || 0,
    duration_seconds: rec.duration_seconds || (rec.runtime_minutes ? rec.runtime_minutes * 60 : 5400),
    is_Full_Feature_Candidate: true,
    is_supplementary: false,
    playback_url:
      rec.playback_url ||
      `https://archive.org/download/${rec.ia_identifier}/${rec.selected_filename || `${rec.ia_identifier}.mp4`}`,
  };
  return {
    identifier: rec.ia_identifier,
    title: rec.ia_title || rec.title || rec.ia_identifier,
    description: rec.description || '',
    year: rec.ia_year || rec.year,
    director: rec.ia_director || rec.director,
    creator: rec.ia_director || rec.director,
    runtime_minutes: rec.runtime_minutes || (rec.duration_seconds ? Math.round(rec.duration_seconds / 60) : 90),
    collection: Array.isArray(rec.collections) && rec.collections.length ? rec.collections : [defaultCollection],
    thumbnail_url: rec.thumbnail_url || `https://archive.org/services/img/${rec.ia_identifier}`,
    source_url: rec.source_url || `https://archive.org/details/${rec.ia_identifier}`,
    video_files: [vf],
    preferred_file: vf,
    rights: rec.rights || {
      ia_identifier: rec.ia_identifier,
      source_url: rec.source_url || `https://archive.org/details/${rec.ia_identifier}`,
      copyright_statement: rec.copyright_statement || 'Public Domain Mark 1.0',
      license_url: rec.license_url || 'https://creativecommons.org/publicdomain/mark/1.0/',
      rights_holder: rec.rights_holder || rec.director || 'Public Domain',
      commercial_use_permitted: Boolean(rec.commercial_use_permitted ?? true),
      redistribution_permitted: Boolean(rec.redistribution_permitted ?? true),
      verification_status: rec.verification_status || 'approved',
      admin_approved: Boolean(rec.admin_approved ?? true),
    },
    already_imported: true,
    existing_import: rec,
    linked_movie_id: rec.movie_id,
  };
}

async function fetchJsonWithTimeout(url: string, timeoutMs = 6000): Promise<any> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const resp = await fetch(url, { signal: controller.signal, headers: { Accept: 'application/json' } });
    if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
    return await resp.json();
  } finally {
    clearTimeout(timer);
  }
}

function parseYear(raw: any): number | undefined {
  if (!raw) return undefined;
  const val = Array.isArray(raw) ? raw[0] : raw;
  const m = String(val).match(/\b(18\d{2}|19\d{2}|20\d{2})\b/);
  return m ? Number(m[1]) : undefined;
}

function parseLengthSeconds(raw: any): number {
  if (!raw) return 0;
  const s = String(raw).trim();
  if (/^\d+(\.\d+)?$/.test(s)) return Math.round(Number(s));
  const parts = s.split(':').map((p) => Number(p));
  if (parts.some(Number.isNaN)) return 0;
  if (parts.length === 3) return Math.round(parts[0] * 3600 + parts[1] * 60 + parts[2]);
  if (parts.length === 2) return Math.round(parts[0] * 60 + parts[1]);
  return 0;
}

function extractRightsFromMetadata(identifier: string, meta: Record<string, any>): IARightsMetadata {
  const licenseUrl = String(meta.licenseurl || meta.license || '').trim() || undefined;
  const rightsStmt = String(meta.rights || meta['Possible copyright status'] || '').trim() || undefined;
  const rawCreator = meta.director || meta.creator;
  const creator = Array.isArray(rawCreator) ? rawCreator.join(', ') : rawCreator ? String(rawCreator) : undefined;
  const combined = `${licenseUrl || ''} ${rightsStmt || ''}`.toLowerCase();
  const isPd = ['publicdomain', 'public domain', 'publicdomain/mark', 'publicdomain/zero', 'cc0', 'no known copyright'].some((k) =>
    combined.includes(k)
  );
  const isCcBy = combined.includes('creativecommons.org/licenses/by') && !combined.includes('-nc');
  return {
    ia_identifier: identifier,
    source_url: `https://archive.org/details/${identifier}`,
    copyright_statement: rightsStmt || (isPd ? 'Public Domain Mark' : 'Unspecified — Pending Admin Verification'),
    license_url: licenseUrl,
    rights_holder: creator,
    commercial_use_permitted: Boolean(isPd || isCcBy),
    redistribution_permitted: Boolean(isPd || isCcBy),
    verification_status: 'pending_verification',
    admin_approved: false,
  };
}

async function hydrateFromArchiveOrgDirectly(item: IAMovieItem): Promise<IAMovieItem> {
  try {
    const data = await fetchJsonWithTimeout(`https://archive.org/metadata/${encodeURIComponent(item.identifier)}`, 6000);
    const meta = data?.metadata || {};
    const rawFiles: any[] = Array.isArray(data?.files) ? data.files : [];
    const suppKeywords = ['trailer', 'sample', 'preview', 'teaser', 'promo', 'clip', 'snippet'];
    const videoFiles: IAVideoFile[] = rawFiles
      .filter((f) => {
        const name = String(f?.name || '').toLowerCase();
        return name.endsWith('.mp4') || name.endsWith('.m4v') || name.endsWith('.webm') || name.endsWith('.mkv');
      })
      .map((f) => {
        const name = String(f.name);
        const lower = name.toLowerCase();
        const duration = parseLengthSeconds(f.length);
        const sizeBytes = Number(f.size || 0) || 0;
        const isSupp = suppKeywords.some((kw) => lower.includes(kw)) || (duration > 0 && duration < 1200);
        const isFull =
          (lower.endsWith('.mp4') || lower.endsWith('.m4v')) &&
          !isSupp &&
          (duration >= 2100 || (duration === 0 && sizeBytes >= 120 * 1024 * 1024));
        return {
          filename: name,
          format: String(f.format || 'MPEG4'),
          size_bytes: sizeBytes,
          duration_seconds: duration,
          width: f.width ? Number(f.width) : undefined,
          height: f.height ? Number(f.height) : undefined,
          is_Full_Feature_Candidate: isFull,
          is_supplementary: isSupp,
          playback_url: `https://archive.org/download/${item.identifier}/${name.split('/').map(encodeURIComponent).join('/')}`,
        };
      })
      .sort((a, b) => {
        const score = (v: IAVideoFile) =>
          (v.is_Full_Feature_Candidate ? 1000 : 0) +
          (v.is_supplementary ? 0 : 100) +
          (v.filename.toLowerCase().endsWith('_512kb.mp4') ? 0 : 10);
        return score(b) - score(a) || b.size_bytes - a.size_bytes;
      });

    const preferred = videoFiles.find((v) => !v.is_supplementary) || videoFiles[0] || item.preferred_file;
    const rawDesc = Array.isArray(meta.description) ? meta.description.join(' ') : meta.description || item.description || '';
    const desc = String(rawDesc).replace(/<[^>]+>/g, ' ').trim();
    return {
      ...item,
      description: desc || item.description,
      year: parseYear(meta.year || meta.date) || item.year,
      runtime_minutes: preferred?.duration_seconds ? Math.round(preferred.duration_seconds / 60) : item.runtime_minutes,
      video_files: videoFiles.length > 0 ? videoFiles : item.video_files,
      preferred_file: preferred,
      rights: item.already_imported ? item.rights : extractRightsFromMetadata(item.identifier, meta),
    };
  } catch {
    if (!item.video_files || item.video_files.length === 0) {
      const localMatch = getLocalImports().find((r) => r.ia_identifier === item.identifier);
      if (localMatch) {
        return mapImportRecordToMovieItem(localMatch);
      }
      const fallbackFile: IAVideoFile = {
        filename: `${item.identifier}.mp4`,
        format: 'MPEG4',
        size_bytes: 0,
        duration_seconds: (item.runtime_minutes || 90) * 60,
        is_Full_Feature_Candidate: true,
        is_supplementary: false,
        playback_url: `https://archive.org/download/${item.identifier}/${item.identifier}.mp4`,
      };
      return { ...item, video_files: [fallbackFile], preferred_file: fallbackFile };
    }
    return item;
  }
}

async function searchArchiveOrgDirectly(
  query: string,
  collection: string,
  page: number,
  rows: number
): Promise<{ items: IAMovieItem[]; total_found: number }> {
  const qParts = ['mediatype:(movies)'];
  if (collection && collection !== 'all') {
    qParts.push(`collection:(${collection})`);
  } else {
    qParts.push('(collection:feature_films OR collection:SciFi_Horror OR collection:comedy_films OR collection:classic_tv)');
  }
  if (query && query.trim()) {
    const safeQ = query.trim().replace(/["\\]/g, ' ');
    qParts.push(`(title:("${safeQ}") OR description:("${safeQ}") OR creator:("${safeQ}"))`);
  }
  const params = new URLSearchParams();
  params.set('q', qParts.join(' AND '));
  ['identifier', 'title', 'description', 'year', 'creator', 'downloads', 'collection', 'licenseurl', 'rights'].forEach((f) =>
    params.append('fl[]', f)
  );
  params.append('sort[]', 'downloads desc');
  params.set('rows', String(Math.max(1, Math.min(50, rows))));
  params.set('page', String(Math.max(1, page)));
  params.set('output', 'json');

  const data = await fetchJsonWithTimeout(`https://archive.org/advancedsearch.php?${params.toString()}`, 6000);
  const respBody = data?.response || {};
  const docs: any[] = Array.isArray(respBody.docs) ? respBody.docs : [];
  const localByIdent = new Map(getLocalImports().map((r) => [r.ia_identifier, r]));

  const items: IAMovieItem[] = docs
    .filter((doc) => doc?.identifier && /^[A-Za-z0-9._-]{2,128}$/.test(String(doc.identifier)))
    .map((doc) => {
      const ident = String(doc.identifier).trim();
      const rawTitle = Array.isArray(doc.title) ? doc.title[0] : doc.title || ident;
      const rawDesc = Array.isArray(doc.description) ? doc.description.join(' ') : doc.description || '';
      const rawCreator = Array.isArray(doc.creator) ? doc.creator.join(', ') : doc.creator;
      const rawColl = Array.isArray(doc.collection) ? doc.collection : doc.collection ? [doc.collection] : [];
      const existing = localByIdent.get(ident);
      const rights = existing?.rights || extractRightsFromMetadata(ident, doc);
      return {
        identifier: ident,
        title: String(rawTitle),
        description: String(rawDesc).replace(/<[^>]+>/g, ' ').trim(),
        year: parseYear(doc.year),
        director: rawCreator ? String(rawCreator) : undefined,
        creator: rawCreator ? String(rawCreator) : undefined,
        collection: rawColl.map(String),
        thumbnail_url: `https://archive.org/services/img/${ident}`,
        source_url: `https://archive.org/details/${ident}`,
        video_files: existing ? [mapImportRecordToMovieItem(existing).preferred_file!] : [],
        preferred_file: existing ? mapImportRecordToMovieItem(existing).preferred_file : undefined,
        rights,
        already_imported: Boolean(existing),
        existing_import: existing,
        linked_movie_id: existing?.movie_id,
      };
    });

  return {
    items,
    total_found: Number(respBody.numFound || items.length),
  };
}

function buildLocalTmdbCandidates(item: IAMovieItem): TMDBMatchCandidate[] {
  const localRecords = getLocalImports();
  const titleLow = (item.title || '').toLowerCase();
  const candidates: TMDBMatchCandidate[] = [];

  for (const rec of localRecords) {
    if (!rec.movie_id) continue;
    const recTitle = String(rec.ia_title || rec.title || '').toLowerCase();
    let score = 0;
    const reasons: string[] = [];
    if (rec.ia_identifier === item.identifier) {
      score += 65;
      reasons.push('Exact Internet Archive identifier match');
    }
    if (recTitle === titleLow) {
      score += 25;
      reasons.push('Exact title match');
    } else if (titleLow && (recTitle.includes(titleLow) || titleLow.includes(recTitle))) {
      score += 15;
      reasons.push('Partial title match');
    }
    if (item.year && (rec.ia_year === item.year || rec.year === item.year)) {
      score += 10;
      reasons.push(`Release year ${item.year} match`);
    }
    if (score > 0) {
      candidates.push({
        tmdb_id: rec.movie_id,
        tmdb_title: rec.ia_title || rec.title,
        tmdb_release_year: rec.ia_year || rec.year,
        tmdb_director: rec.ia_director || rec.director,
        tmdb_runtime_minutes: rec.runtime_minutes || 90,
        confidence_score: Math.min(100, score),
        match_reasons: reasons,
        requires_admin_confirmation: score < 85,
      });
    }
  }
  candidates.sort((a, b) => b.confidence_score - a.confidence_score);
  return candidates;
}

export default function InternetArchiveCMS() {
  const [activeTab, setActiveTab] = useState<'discover' | 'imports' | 'sync'>('discover');

  // Search & Discover State
  const [query, setQuery] = useState('');
  const [collection, setCollection] = useState('feature_films');
  const [page, setPage] = useState(1);
  const [searchResults, setSearchResults] = useState<IAMovieItem[]>([]);
  const [totalFound, setTotalFound] = useState(0);
  const [searchLoading, setSearchLoading] = useState(false);

  // Imports & Verification State
  const [imports, setImports] = useState<any[]>([]);
  const [importsSummary, setImportsSummary] = useState({
    total_imports: 0,
    pending_verification: 0,
    approved: 0,
    rejected: 0,
    published: 0,
  });
  const [statusFilter, setStatusFilter] = useState<string>('');
  const [importsLoading, setImportsLoading] = useState(false);

  // Modals & Action States
  const [inspectItem, setInspectItem] = useState<IAMovieItem | null>(null);
  const [previewVideoUrl, setPreviewVideoUrl] = useState<string | null>(null);

  const [matchingItem, setMatchingItem] = useState<IAMovieItem | null>(null);
  const [tmdbMatchLoading, setTmdbMatchLoading] = useState(false);
  const [tmdbMatches, setTmdbMatches] = useState<{
    best_match?: TMDBMatchCandidate;
    candidates: TMDBMatchCandidate[];
  } | null>(null);

  const [importModalItem, setImportModalItem] = useState<IAMovieItem | null>(null);
  const [importForm, setImportForm] = useState({
    selected_filename: '',
    tmdb_id: '' as string | number,
    verification_status: 'pending_verification',
    commercial_use_permitted: false,
    redistribution_permitted: false,
    license_url: '',
    copyright_statement: '',
    rights_holder: '',
    geographic_restrictions: 'Worldwide',
    notes: '',
    publish_after_approval: false,
    set_as_preferred_source: false,
  });
  const [submittingImport, setSubmittingImport] = useState(false);

  // Sync Tab State
  const [syncCollection, setSyncCollection] = useState('feature_films');
  const [syncQuery, setSyncQuery] = useState('');
  const [syncBatchSize, setSyncBatchSize] = useState(5);
  const [syncRunning, setSyncRunning] = useState(false);
  const [syncReport, setSyncReport] = useState<any | null>(null);

  const [bannerMessage, setBannerMessage] = useState<{
    type: 'success' | 'error';
    text: string;
  } | null>(null);

  const showToast = (type: 'success' | 'error', text: string) => {
    setBannerMessage({ type, text });
    setTimeout(() => setBannerMessage(null), 6000);
  };

  const fetchSearch = useCallback(
    async (targetPage = page) => {
      setSearchLoading(true);
      try {
        // 1. Try FastAPI backend first
        try {
          const res = await api.get('/admin/internet-archive/search', {
            params: {
              q: query,
              query,
              collection,
              page: targetPage,
              rows: 12,
              hydrate: false,
            },
            timeout: 8000,
          });
          const apiItems: IAMovieItem[] = res.data?.items || [];
          if (apiItems.length > 0) {
            setSearchResults(apiItems);
            setTotalFound(res.data?.total_found || apiItems.length);
            return;
          }
        } catch {
          // Backend offline or timed out — fall through to direct archive.org query
        }

        // 2. Try direct browser fetch to archive.org/advancedsearch.php (CORS-enabled)
        try {
          const directRes = await searchArchiveOrgDirectly(query, collection, targetPage, 12);
          if (directRes.items.length > 0) {
            setSearchResults(directRes.items);
            setTotalFound(directRes.total_found);
            return;
          }
        } catch {
          // Offline or archive.org unreachable — fall through to local verified catalog
        }

        // 3. Offline / sandbox fallback to verified public-domain catalog + localStorage imports
        const qLow = (query || '').trim().toLowerCase();
        const filtered = getLocalImports()
          .filter((rec) => {
            if (collection && collection !== 'all' && Array.isArray(rec.collections) && rec.collections.length > 0) {
              if (!rec.collections.includes(collection)) return false;
            }
            if (!qLow) return true;
            const hay = `${rec.ia_title || rec.title || ''} ${rec.description || ''} ${rec.ia_director || rec.director || ''} ${rec.ia_identifier || ''}`.toLowerCase();
            return hay.includes(qLow);
          })
          .map((rec) => mapImportRecordToMovieItem(rec, collection));

        setSearchResults(filtered);
        setTotalFound(filtered.length);
      } finally {
        setSearchLoading(false);
      }
    },
    [query, collection, page]
  );

  const fetchImports = useCallback(async () => {
    setImportsLoading(true);
    try {
      const res = await api.get('/admin/internet-archive/imports', {
        params: statusFilter ? { verification_status: statusFilter } : {},
      });
      setImports(res.data?.items || []);
      if (res.data?.summary) {
        setImportsSummary(res.data.summary);
      }
    } catch {
      const allRecords = getLocalImports();
      const filtered = statusFilter
        ? allRecords.filter(
            (r) => (r.verification_status || r.rights?.verification_status) === statusFilter
          )
        : allRecords;
      setImports(filtered);
      setImportsSummary(computeSummaryFromImports(allRecords));
    } finally {
      setImportsLoading(false);
    }
  }, [statusFilter]);

  useEffect(() => {
    if (activeTab === 'discover') {
      fetchSearch(page);
    } else if (activeTab === 'imports') {
      fetchImports();
    }
  }, [activeTab, page, collection, statusFilter]);

  const hydrateMovieItem = async (item: IAMovieItem): Promise<IAMovieItem> => {
    if (item.video_files && item.video_files.length > 0) {
      return item;
    }
    try {
      const res = await api.get(`/admin/internet-archive/metadata/${item.identifier}`);
      if (res.data?.identifier) {
        return res.data;
      }
    } catch {
      // Backend unavailable — hydrate directly from archive.org metadata API or local store
    }
    return hydrateFromArchiveOrgDirectly(item);
  };

  const handleOpenInspect = async (item: IAMovieItem) => {
    const hydrated = await hydrateMovieItem(item);
    setInspectItem(hydrated);
    const firstFile = hydrated.preferred_file || hydrated.video_files?.[0];
    setPreviewVideoUrl(
      hydrated.primary_stream_url ||
        firstFile?.playback_url ||
        firstFile?.stream_url ||
        null
    );
  };

  const handleOpenTmdbMatch = async (item: IAMovieItem) => {
    setMatchingItem(item);
    setTmdbMatchLoading(true);
    setTmdbMatches(null);
    try {
      const res = await api.post(`/admin/internet-archive/match-tmdb/${item.identifier}`);
      setTmdbMatches({
        best_match: res.data?.best_match,
        candidates: res.data?.matches || res.data?.candidates || [],
      });
    } catch {
      const localCandidates = buildLocalTmdbCandidates(item);
      setTmdbMatches({
        best_match: localCandidates[0],
        candidates: localCandidates,
      });
    } finally {
      setTmdbMatchLoading(false);
    }
  };

  const handleOpenImportModal = async (item: IAMovieItem, prefilledTmdbId?: number) => {
    const hydrated = await hydrateMovieItem(item);
    setImportModalItem(hydrated);
    const prefFile = hydrated.preferred_file || hydrated.video_files?.[0];
    setImportForm({
      selected_filename:
        hydrated.primary_filename || prefFile?.filename || '',
      tmdb_id:
        prefilledTmdbId ||
        hydrated.linked_movie_id ||
        hydrated.existing_import?.movie_id ||
        '',
      verification_status:
        hydrated.existing_import?.verification_status ||
        hydrated.rights?.verification_status ||
        'pending_verification',
      commercial_use_permitted: Boolean(hydrated.rights?.commercial_use_permitted),
      redistribution_permitted: Boolean(hydrated.rights?.redistribution_permitted),
      license_url: hydrated.rights?.license_url || '',
      copyright_statement: hydrated.rights?.copyright_statement || '',
      rights_holder: hydrated.rights?.rights_holder || hydrated.creator || '',
      geographic_restrictions:
        hydrated.rights?.geographic_restrictions || 'Worldwide',
      notes: hydrated.rights?.notes || '',
      publish_after_approval: false,
      set_as_preferred_source: false,
    });
  };

  const handleSubmitImport = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!importModalItem) return;
    setSubmittingImport(true);
    const payload = {
      ia_identifier: importModalItem.identifier,
      selected_filename: importForm.selected_filename || undefined,
      tmdb_id: importForm.tmdb_id ? Number(importForm.tmdb_id) : undefined,
      verification_status: importForm.verification_status,
      commercial_use_permitted: importForm.commercial_use_permitted,
      redistribution_permitted: importForm.redistribution_permitted,
      license_url: importForm.license_url || undefined,
      copyright_statement: importForm.copyright_statement || undefined,
      rights_holder: importForm.rights_holder || undefined,
      geographic_restrictions: importForm.geographic_restrictions || 'Worldwide',
      notes: importForm.notes || undefined,
      publish_after_approval:
        importForm.verification_status === 'approved' && importForm.publish_after_approval,
      set_as_preferred_source:
        importForm.verification_status === 'approved' && importForm.set_as_preferred_source,
    };
    try {
      const res = await api.post('/admin/internet-archive/import', payload);
      showToast('success', res.data?.message || 'Movie imported from Internet Archive.');
      setImportModalItem(null);
      fetchSearch(page);
      fetchImports();
    } catch {
      const chosenFile =
        importModalItem.video_files.find((f) => f.filename === importForm.selected_filename) ||
        importModalItem.preferred_file ||
        importModalItem.video_files[0];
      upsertLocalImport({
        ia_identifier: importModalItem.identifier,
        movie_id: payload.tmdb_id,
        title: importModalItem.title,
        ia_title: importModalItem.title,
        year: importModalItem.year,
        ia_year: importModalItem.year,
        director: importModalItem.director,
        ia_director: importModalItem.director,
        description: importModalItem.description,
        runtime_minutes: importModalItem.runtime_minutes,
        duration_seconds: chosenFile?.duration_seconds || (importModalItem.runtime_minutes || 90) * 60,
        size_bytes: chosenFile?.size_bytes || 0,
        selected_filename: payload.selected_filename || chosenFile?.filename || `${importModalItem.identifier}.mp4`,
        playback_url:
          chosenFile?.playback_url ||
          `https://archive.org/download/${importModalItem.identifier}/${payload.selected_filename || `${importModalItem.identifier}.mp4`}`,
        thumbnail_url: importModalItem.thumbnail_url,
        source_url: importModalItem.source_url || `https://archive.org/details/${importModalItem.identifier}`,
        collections: importModalItem.collection,
        verification_status: payload.verification_status,
        admin_approved: payload.verification_status === 'approved',
        is_published: Boolean(payload.publish_after_approval),
        preferred_source: payload.set_as_preferred_source ? 'internet_archive' : undefined,
        stream_Reachable: true,
        rights: {
          ia_identifier: importModalItem.identifier,
          source_url: importModalItem.source_url || `https://archive.org/details/${importModalItem.identifier}`,
          copyright_statement: payload.copyright_statement,
          license_url: payload.license_url,
          rights_holder: payload.rights_holder,
          commercial_use_permitted: payload.commercial_use_permitted,
          redistribution_permitted: payload.redistribution_permitted,
          geographic_restrictions: payload.geographic_restrictions,
          verification_status: payload.verification_status,
          admin_approved: payload.verification_status === 'approved',
          notes: payload.notes,
        },
      });
      showToast('success', `Saved '${importModalItem.title}' locally in Rights & Source Manager.`);
      setImportModalItem(null);
      fetchSearch(page);
      fetchImports();
    } finally {
      setSubmittingImport(false);
    }
  };

  const handleQuickVerify = async (
    identifier: string,
    verificationStatus: 'approved' | 'rejected' | 'pending_verification',
    publishAfterApproval = true
  ) => {
    try {
      await api.post(`/admin/internet-archive/imports/${identifier}/verify`, null, {
        params: {
          verification_status: verificationStatus,
          publish_after_approval: publishAfterApproval,
        },
      });
      showToast(
        'success',
        `Updated '${identifier}' verification status to ${verificationStatus}.`
      );
      fetchImports();
    } catch {
      const updated = getLocalImports().map((rec) => {
        if (rec.ia_identifier !== identifier) return rec;
        const approved = verificationStatus === 'approved';
        return {
          ...rec,
          verification_status: verificationStatus,
          admin_approved: approved,
          is_published: approved ? publishAfterApproval : false,
          rights: {
            ...(rec.rights || {}),
            verification_status: verificationStatus,
            admin_approved: approved,
          },
        };
      });
      saveLocalImports(updated);
      showToast(
        'success',
        `Updated '${identifier}' status to ${verificationStatus} in local manager.`
      );
      fetchImports();
    }
  };

  const handleSetPreferredSource = async (
    movieId: number,
    preferredSource: 'internet_archive' | 'cloudflare' | 'direct'
  ) => {
    try {
      await api.post('/admin/internet-archive/sources/preference', {
        movie_id: movieId,
        preferred_source: preferredSource,
      });
      showToast(
        'success',
        `Movie #${movieId} preferred playback source set to ${preferredSource}.`
      );
      fetchImports();
    } catch {
      const updated = getLocalImports().map((rec) =>
        rec.movie_id === movieId ? { ...rec, preferred_source: preferredSource } : rec
      );
      saveLocalImports(updated);
      showToast(
        'success',
        `Movie #${movieId} preferred playback source set to ${preferredSource}.`
      );
      fetchImports();
    }
  };

  const handleCloudflareTransfer = async (identifier: string) => {
    try {
      const res = await api.post(`/admin/internet-archive/cloudflare-transfer/${identifier}`);
      showToast('success', res.data?.message || 'Cloudflare Stream transfer initiated.');
      fetchImports();
    } catch (err: any) {
      showToast(
        'error',
        err?.response?.data?.detail ||
          (!err?.response
            ? 'Backend server is offline — start the FastAPI server to initiate Cloudflare Stream transfers.'
            : 'Cloudflare Stream transfer requires approved rights & redistribution permission.')
      );
    }
  };

  const handleRunDiscoverySync = async (e: React.FormEvent) => {
    e.preventDefault();
    setSyncRunning(true);
    setSyncReport(null);
    try {
      const res = await api.post('/admin/internet-archive/discover-sync', null, {
        params: {
          collection: syncCollection,
          query: syncQuery,
          batch_size: syncBatchSize,
        },
      });
      setSyncReport(res.data);
      showToast(
        'success',
        `Discovery batch finished: ${res.data?.queued_for_verification || 0} candidate movies queued for verification.`
      );
      fetchImports();
    } catch {
      try {
        let candidates: IAMovieItem[] = [];
        try {
          const direct = await searchArchiveOrgDirectly(syncQuery, syncCollection, 1, syncBatchSize);
          candidates = direct.items;
        } catch {
          candidates = getLocalImports()
            .slice(0, syncBatchSize)
            .map((r) => mapImportRecordToMovieItem(r, syncCollection));
        }
        const existingIds = new Set(getLocalImports().map((r) => r.ia_identifier));
        const discoveredItems: any[] = [];
        let queued = 0;
        let skipped = 0;

        for (const item of candidates.slice(0, syncBatchSize)) {
          if (existingIds.has(item.identifier)) {
            skipped += 1;
            continue;
          }
          const hydrated = await hydrateFromArchiveOrgDirectly(item);
          const pref = hydrated.preferred_file || hydrated.video_files[0];
          const tmdbCands = buildLocalTmdbCandidates(hydrated);
          upsertLocalImport({
            ia_identifier: hydrated.identifier,
            title: hydrated.title,
            ia_title: hydrated.title,
            year: hydrated.year,
            ia_year: hydrated.year,
            director: hydrated.director,
            ia_director: hydrated.director,
            description: hydrated.description,
            selected_filename: pref?.filename || `${hydrated.identifier}.mp4`,
            playback_url: pref?.playback_url || `https://archive.org/download/${hydrated.identifier}/${hydrated.identifier}.mp4`,
            thumbnail_url: hydrated.thumbnail_url,
            source_url: hydrated.source_url,
            verification_status: 'pending_verification',
            admin_approved: false,
            is_published: false,
            stream_Reachable: Boolean(pref?.playback_url),
            rights: hydrated.rights,
          });
          queued += 1;
          discoveredItems.push({
            ia_identifier: hydrated.identifier,
            title: hydrated.title,
            tmdb_confidence: tmdbCands[0]?.confidence_score || 0,
            verification_status: 'pending_verification',
          });
        }

        setSyncReport({
          scanned: candidates.slice(0, syncBatchSize).length,
          queued_for_verification: queued,
          skipped_duplicates: skipped,
          discovered_items: discoveredItems,
        });
        showToast(
          'success',
          `Discovery batch finished: ${queued} candidate movie(s) queued for verification.`
        );
        fetchImports();
      } catch {
        showToast('error', 'Unable to reach Internet Archive or local catalog.');
      }
    } finally {
      setSyncRunning(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* Top Header */}
      <div className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-4 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-6 shadow-sm">
        <div>
          <div className="flex items-center gap-2.5">
            <div className="w-10 h-10 rounded-xl bg-sky-500/10 text-sky-600 dark:text-sky-400 flex items-center justify-center">
              <Globe className="w-5 h-5" />
            </div>
            <div>
              <h1 className="text-2xl font-bold text-zinc-900 dark:text-white">
                Internet Archive Hybrid Streaming Hub
              </h1>
              <p className="text-sm text-zinc-500 dark:text-zinc-400">
                Discover full-length feature films, inspect MP4 streams, verify copyright licenses, match with TMDB, and manage hybrid playback sources.
              </p>
            </div>
          </div>
        </div>

        {/* Navigation Tabs */}
        <div className="flex flex-wrap items-center gap-2 bg-zinc-100 dark:bg-surface-800 p-1.5 rounded-xl">
          <button
            onClick={() => setActiveTab('discover')}
            className={`px-4 py-2 rounded-lg text-sm font-semibold transition flex items-center gap-2 ${
              activeTab === 'discover'
                ? 'bg-white dark:bg-surface-900 text-zinc-900 dark:text-white shadow-sm'
                : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <Search className="w-4 h-4" />
            Search & Discover
          </button>
          <button
            onClick={() => setActiveTab('imports')}
            className={`px-4 py-2 rounded-lg text-sm font-semibold transition flex items-center gap-2 ${
              activeTab === 'imports'
                ? 'bg-white dark:bg-surface-900 text-zinc-900 dark:text-white shadow-sm'
                : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <ShieldCheck className="w-4 h-4" />
            Rights & Source Manager
            {importsSummary.pending_verification > 0 && (
              <span className="px-2 py-0.5 text-xs rounded-full bg-amber-500/20 text-amber-600 dark:text-amber-400 font-bold">
                {importsSummary.pending_verification}
              </span>
            )}
          </button>
          <button
            onClick={() => setActiveTab('sync')}
            className={`px-4 py-2 rounded-lg text-sm font-semibold transition flex items-center gap-2 ${
              activeTab === 'sync'
                ? 'bg-white dark:bg-surface-900 text-zinc-900 dark:text-white shadow-sm'
                : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <RefreshCw className="w-4 h-4" />
            Auto-Discovery Batch
          </button>
        </div>
      </div>

      {/* Toast Notification Banner */}
      {bannerMessage && (
        <div
          className={`p-4 rounded-xl border flex items-center justify-between ${
            bannerMessage.type === 'success'
              ? 'bg-emerald-500/10 border-emerald-500/30 text-emerald-700 dark:text-emerald-300'
              : 'bg-rose-500/10 border-rose-500/30 text-rose-700 dark:text-rose-300'
          }`}
        >
          <div className="flex items-center gap-2 text-sm font-medium">
            {bannerMessage.type === 'success' ? (
              <CheckCircle2 className="w-4 h-4 shrink-0" />
            ) : (
              <AlertTriangle className="w-4 h-4 shrink-0" />
            )}
            <span>{bannerMessage.text}</span>
          </div>
          <button onClick={() => setBannerMessage(null)} className="text-xs underline ml-4">
            Dismiss
          </button>
        </div>
      )}

      {/* TAB 1: SEARCH & DISCOVER */}
      {activeTab === 'discover' && (
        <div className="space-y-6">
          {/* Search Controls */}
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-5 shadow-sm">
            <form
              onSubmit={(e) => {
                e.preventDefault();
                setPage(1);
                fetchSearch(1);
              }}
              className="grid grid-cols-1 md:grid-cols-12 gap-4"
            >
              <div className="md:col-span-6 relative">
                <Search className="w-4 h-4 text-zinc-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                <input
                  type="text"
                  value={query}
                  onChange={(e) => setQuery(e.target.value)}
                  placeholder="Search Internet Archive feature films by title, director, year, or identifier..."
                  className="w-full pl-10 pr-4 py-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-sm text-zinc-900 dark:text-white focus:outline-none focus:ring-2 focus:ring-sky-500"
                />
              </div>

              <div className="md:col-span-4">
                <select
                  value={collection}
                  onChange={(e) => {
                    setCollection(e.target.value);
                    setPage(1);
                  }}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-sm text-zinc-900 dark:text-white focus:outline-none focus:ring-2 focus:ring-sky-500"
                >
                  {COLLECTIONS.map((c) => (
                    <option key={c.id} value={c.id}>
                      Collection: {c.label}
                    </option>
                  ))}
                </select>
              </div>

              <div className="md:col-span-2">
                <button
                  type="submit"
                  disabled={searchLoading}
                  className="w-full py-2.5 px-4 rounded-xl bg-zinc-900 hover:bg-zinc-800 dark:bg-white dark:hover:bg-zinc-200 text-white dark:text-zinc-900 font-semibold text-sm transition flex items-center justify-center gap-2 disabled:opacity-50"
                >
                  {searchLoading ? (
                    <RefreshCw className="w-4 h-4 animate-spin" />
                  ) : (
                    <Search className="w-4 h-4" />
                  )}
                  Search
                </button>
              </div>
            </form>

            <div className="mt-4 flex flex-wrap items-center justify-between text-xs text-zinc-500 dark:text-zinc-400 gap-2">
              <span>
                Showing eligible full-length movie candidates from{' '}
                <code className="text-sky-600 dark:text-sky-400">archive.org/advancedsearch.php</code>{' '}
                ({totalFound.toLocaleString()} total matches in archive)
              </span>
              <span className="flex items-center gap-1.5">
                <ShieldCheck className="w-3.5 h-3.5 text-emerald-500" />
                Trailers, samples & non-MP4 derivatives are automatically filtered
              </span>
            </div>
          </div>

          {/* Results Grid */}
          {searchLoading ? (
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-12 text-center">
              <RefreshCw className="w-8 h-8 text-sky-500 animate-spin mx-auto mb-3" />
              <p className="text-sm font-medium text-zinc-700 dark:text-zinc-300">
                Querying Internet Archive & inspecting available MP4 video derivatives...
              </p>
            </div>
          ) : searchResults.length === 0 ? (
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-12 text-center">
              <Film className="w-10 h-10 text-zinc-400 mx-auto mb-3" />
              <p className="text-base font-semibold text-zinc-800 dark:text-zinc-200">
                No eligible full-length MP4 movies found for this query
              </p>
              <p className="text-xs text-zinc-500 mt-1">
                Try another keyword or switch collection to Feature Films or Sci-Fi & Horror.
              </p>
            </div>
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-5">
              {searchResults.map((item) => {
                const primaryFile = item.preferred_file || item.video_files?.[0];
                const isImported = Boolean(item.already_imported || item.existing_import);
                return (
                  <div
                    key={item.identifier}
                    className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl overflow-hidden shadow-sm flex flex-col justify-between"
                  >
                    <div>
                      {/* Thumbnail & Badges */}
                      <div className="relative h-44 bg-zinc-900 overflow-hidden">
                        <img
                          src={item.thumbnail_url}
                          alt={item.title}
                          className="w-full h-full object-cover opacity-90"
                          onError={(e) => {
                            (e.target as HTMLImageElement).style.display = 'none';
                          }}
                        />
                        <div className="absolute inset-0 bg-gradient-to-t from-black/85 via-black/30 to-transparent" />

                        <div className="absolute top-3 left-3 flex flex-wrap gap-1.5">
                          <span className="px-2.5 py-1 rounded-full text-[11px] font-bold bg-sky-500/90 text-white">
                            IA • {(item.primary_format || 'MP4').toUpperCase()}
                          </span>
                          {item.year && (
                            <span className="px-2.5 py-1 rounded-full text-[11px] font-semibold bg-black/70 text-white">
                              {item.year}
                            </span>
                          )}
                        </div>

                        <div className="absolute top-3 right-3">
                          {isImported ? (
                            <span className="px-2.5 py-1 rounded-full text-[11px] font-bold bg-emerald-500/90 text-white flex items-center gap-1">
                              <CheckCircle2 className="w-3 h-3" /> Imported
                            </span>
                          ) : item.rights?.commercial_use_permitted ? (
                            <span className="px-2.5 py-1 rounded-full text-[11px] font-semibold bg-emerald-950/90 text-emerald-300 border border-emerald-500/40">
                              Public Domain / CC
                            </span>
                          ) : (
                            <span className="px-2.5 py-1 rounded-full text-[11px] font-semibold bg-amber-950/90 text-amber-300 border border-amber-500/40">
                              Verify License
                            </span>
                          )}
                        </div>

                        <div className="absolute bottom-3 left-3 right-3">
                          <h3 className="text-base font-bold text-white line-clamp-1">
                            {item.title}
                          </h3>
                          <p className="text-xs text-zinc-300 line-clamp-1">
                            ID: <code className="text-sky-300">{item.identifier}</code>
                            {item.director ? ` • Dir: ${item.director}` : ''}
                          </p>
                        </div>
                      </div>

                      {/* Metadata Body */}
                      <div className="p-4 space-y-3">
                        <p className="text-xs text-zinc-600 dark:text-zinc-400 line-clamp-2 min-h-[2rem]">
                          {item.description || 'No description provided by Internet Archive metadata.'}
                        </p>

                        <div className="grid grid-cols-2 gap-2 pt-1 text-xs">
                          <div className="p-2 rounded-lg bg-zinc-50 dark:bg-surface-800/70 flex items-center gap-2 text-zinc-700 dark:text-zinc-300">
                            <Clock className="w-3.5 h-3.5 text-sky-500 shrink-0" />
                            <span>
                              {item.runtime_minutes
                                ? `${item.runtime_minutes} mins`
                                : formatDuration(primaryFile?.duration_seconds || 0)}
                            </span>
                          </div>
                          <div className="p-2 rounded-lg bg-zinc-50 dark:bg-surface-800/70 flex items-center gap-2 text-zinc-700 dark:text-zinc-300">
                            <HardDrive className="w-3.5 h-3.5 text-sky-500 shrink-0" />
                            <span>{formatBytes(primaryFile?.size_bytes || 0)}</span>
                          </div>
                        </div>

                        <div className="text-[11px] text-zinc-500 dark:text-zinc-400 flex items-center justify-between pt-1">
                          <span className="truncate max-w-[70%]">
                            Rights: {item.rights?.copyright_statement || item.rights?.license_url || 'Unverified'}
                          </span>
                          <a
                            href={item.source_page_url || item.source_url || `https://archive.org/details/${item.identifier}`}
                            target="_blank"
                            rel="noreferrer"
                            className="text-sky-600 dark:text-sky-400 hover:underline inline-flex items-center gap-1"
                          >
                            Archive <ExternalLink className="w-3 h-3" />
                          </a>
                        </div>
                      </div>
                    </div>

                    {/* Action Footer */}
                    <div className="p-4 pt-0 grid grid-cols-3 gap-2">
                      <button
                        onClick={() => handleOpenInspect(item)}
                        className="px-2.5 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 hover:bg-zinc-50 dark:hover:bg-surface-800 text-xs font-semibold text-zinc-700 dark:text-zinc-200 flex items-center justify-center gap-1.5"
                      >
                        <Play className="w-3.5 h-3.5 text-sky-500" />
                        Preview
                      </button>
                      <button
                        onClick={() => handleOpenTmdbMatch(item)}
                        className="px-2.5 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 hover:bg-zinc-50 dark:hover:bg-surface-800 text-xs font-semibold text-zinc-700 dark:text-zinc-200 flex items-center justify-center gap-1.5"
                      >
                        <Sparkles className="w-3.5 h-3.5 text-amber-500" />
                        TMDB Match
                      </button>
                      <button
                        onClick={() => handleOpenImportModal(item)}
                        className="px-2.5 py-2 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold flex items-center justify-center gap-1.5"
                      >
                        <ShieldCheck className="w-3.5 h-3.5" />
                        {isImported ? 'Edit Rights' : 'Import'}
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          )}

          {/* Pagination */}
          <div className="flex items-center justify-between bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl p-4">
            <button
              disabled={page <= 1 || searchLoading}
              onClick={() => setPage((p) => Math.max(1, p - 1))}
              className="px-3.5 py-2 rounded-lg border border-zinc-200 dark:border-surface-700 text-xs font-semibold text-zinc-700 dark:text-zinc-200 disabled:opacity-40 flex items-center gap-1"
            >
              <ChevronLeft className="w-4 h-4" /> Previous Page
            </button>
            <span className="text-xs font-semibold text-zinc-600 dark:text-zinc-400">
              Page {page}
            </span>
            <button
              disabled={searchResults.length === 0 || searchLoading}
              onClick={() => setPage((p) => p + 1)}
              className="px-3.5 py-2 rounded-lg border border-zinc-200 dark:border-surface-700 text-xs font-semibold text-zinc-700 dark:text-zinc-200 disabled:opacity-40 flex items-center gap-1"
            >
              Next Page <ChevronRight className="w-4 h-4" />
            </button>
          </div>
        </div>
      )}

      {/* TAB 2: RIGHTS & SOURCE MANAGER */}
      {activeTab === 'imports' && (
        <div className="space-y-6">
          {/* Summary Metrics */}
          <div className="grid grid-cols-2 md:grid-cols-5 gap-4">
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4">
              <p className="text-xs text-zinc-500">Total Imported</p>
              <p className="text-2xl font-bold text-zinc-900 dark:text-white mt-1">
                {importsSummary.total_imports}
              </p>
            </div>
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4">
              <p className="text-xs text-amber-600 dark:text-amber-400">Pending Verification</p>
              <p className="text-2xl font-bold text-amber-600 dark:text-amber-400 mt-1">
                {importsSummary.pending_verification}
              </p>
            </div>
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4">
              <p className="text-xs text-emerald-600 dark:text-emerald-400">Rights Approved</p>
              <p className="text-2xl font-bold text-emerald-600 dark:text-emerald-400 mt-1">
                {importsSummary.approved}
              </p>
            </div>
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4">
              <p className="text-xs text-sky-600 dark:text-sky-400">Active & Published</p>
              <p className="text-2xl font-bold text-sky-600 dark:text-sky-400 mt-1">
                {importsSummary.published}
              </p>
            </div>
            <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4">
              <p className="text-xs text-rose-600 dark:text-rose-400">Rejected / Revoked</p>
              <p className="text-2xl font-bold text-rose-600 dark:text-rose-400 mt-1">
                {importsSummary.rejected}
              </p>
            </div>
          </div>

          {/* Filter Bar */}
          <div className="flex flex-wrap items-center justify-between gap-3 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4">
            <div className="flex items-center gap-2">
              <SlidersHorizontal className="w-4 h-4 text-zinc-400" />
              <span className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                Filter by Verification Status:
              </span>
              {['', 'pending_verification', 'approved', 'rejected'].map((st) => (
                <button
                  key={st || 'all'}
                  onClick={() => setStatusFilter(st)}
                  className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition ${
                    statusFilter === st
                      ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-900'
                      : 'bg-zinc-100 dark:bg-surface-800 text-zinc-600 dark:text-zinc-400'
                  }`}
                >
                  {st === ''
                    ? 'All'
                    : st === 'pending_verification'
                    ? 'Pending Verification'
                    : st.charAt(0).toUpperCase() + st.slice(1)}
                </button>
              ))}
            </div>
            <button
              onClick={fetchImports}
              className="px-3 py-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 text-xs font-semibold text-zinc-700 dark:text-zinc-300 flex items-center gap-1.5"
            >
              <RefreshCw className="w-3.5 h-3.5" /> Refresh
            </button>
          </div>

          {/* Imports Table */}
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl overflow-hidden shadow-sm">
            {importsLoading ? (
              <div className="p-12 text-center text-sm text-zinc-500">
                Loading Internet Archive imports...
              </div>
            ) : imports.length === 0 ? (
              <div className="p-12 text-center">
                <ShieldAlert className="w-10 h-10 text-zinc-400 mx-auto mb-2" />
                <p className="text-sm font-semibold text-zinc-800 dark:text-zinc-200">
                  No Internet Archive imports in this filter yet
                </p>
                <p className="text-xs text-zinc-500 mt-1">
                  Use the Search & Discover tab or Auto-Discovery Batch tab to import feature films.
                </p>
              </div>
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full text-left border-collapse">
                  <thead>
                    <tr className="border-b border-zinc-200 dark:border-surface-800 text-[11px] font-bold uppercase text-zinc-500 dark:text-zinc-400 bg-zinc-50/60 dark:bg-surface-800/40">
                      <th className="py-3.5 px-4">Movie & Identifier</th>
                      <th className="py-3.5 px-4">Catalog & TMDB Match</th>
                      <th className="py-3.5 px-4">Rights & License</th>
                      <th className="py-3.5 px-4">Stream Health</th>
                      <th className="py-3.5 px-4 text-right">Actions & Source Control</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-zinc-200 dark:divide-surface-800 text-xs">
                    {imports.map((rec) => {
                      const rights = rec.rights || {};
                      const vStatus =
                        rec.verification_status ||
                        rights.verification_status ||
                        'pending_verification';
                      const canTransferCf =
                        vStatus === 'approved' && Boolean(rights.redistribution_permitted);

                      return (
                        <tr
                          key={rec.ia_identifier}
                          className="hover:bg-zinc-50/80 dark:hover:bg-surface-800/40"
                        >
                          <td className="py-4 px-4">
                            <div className="flex items-center gap-3">
                              {rec.thumbnail_url && (
                                <img
                                  src={rec.thumbnail_url}
                                  alt={rec.title}
                                  className="w-10 h-14 object-cover rounded-lg bg-zinc-800 shrink-0"
                                />
                              )}
                              <div>
                                <div className="font-bold text-zinc-900 dark:text-white">
                                  {rec.title}
                                </div>
                                <div className="text-[11px] text-zinc-500">
                                  ID: <code>{rec.ia_identifier}</code>{' '}
                                  {rec.year ? `(${rec.year})` : ''}
                                </div>
                                <div className="text-[11px] text-sky-600 dark:text-sky-400 truncate max-w-xs">
                                  File: {rec.selected_filename}
                                </div>
                              </div>
                            </div>
                          </td>

                          <td className="py-4 px-4">
                            {rec.movie_id ? (
                              <div className="space-y-1">
                                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-zinc-100 dark:bg-surface-800 font-semibold text-zinc-800 dark:text-zinc-200">
                                  Catalog ID #{rec.movie_id}
                                </span>
                                {rec.tmdb_match?.confidence_score > 0 && (
                                  <div className="text-[11px] text-zinc-500">
                                    Confidence: {rec.tmdb_match.confidence_score}%
                                  </div>
                                )}
                              </div>
                            ) : (
                              <span className="text-zinc-400">Unlinked</span>
                            )}
                          </td>

                          <td className="py-4 px-4">
                            <div className="space-y-1">
                              <span
                                className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-bold ${
                                  vStatus === 'approved'
                                    ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                                    : vStatus === 'rejected'
                                    ? 'bg-rose-500/15 text-rose-600 dark:text-rose-400'
                                    : 'bg-amber-500/15 text-amber-600 dark:text-amber-400'
                                }`}
                              >
                                {vStatus === 'approved'
                                  ? 'Approved'
                                  : vStatus === 'rejected'
                                  ? 'Rejected'
                                  : 'Pending Verification'}
                              </span>
                              <div className="text-[11px] text-zinc-500 truncate max-w-[200px]">
                                {rights.copyright_statement || rights.license_url || 'No license URL'}
                              </div>
                              <div className="text-[10px] text-zinc-400">
                                Commercial: {rights.commercial_use_permitted ? 'Yes' : 'No'} •
                                Redistribute: {rights.redistribution_permitted ? 'Yes' : 'No'}
                              </div>
                            </div>
                          </td>

                          <td className="py-4 px-4">
                            <div className="space-y-1">
                              {rec.stream_Reachable ? (
                                <span className="text-emerald-600 dark:text-emerald-400 font-semibold flex items-center gap-1">
                                  <CheckCircle2 className="w-3.5 h-3.5" /> HTTP 200 OK
                                </span>
                              ) : (
                                <span className="text-amber-600 dark:text-amber-400 font-semibold flex items-center gap-1">
                                  <AlertTriangle className="w-3.5 h-3.5" /> Unverified
                                </span>
                              )}
                              {rec.cloudflare_stream_uid && (
                                <div className="text-[11px] text-orange-500 font-semibold">
                                  CF UID: {rec.cloudflare_stream_uid.slice(0, 10)}...
                                </div>
                              )}
                            </div>
                          </td>

                          <td className="py-4 px-4 text-right">
                            <div className="flex flex-wrap items-center justify-end gap-1.5">
                              {vStatus !== 'approved' && (
                                <button
                                  onClick={() =>
                                    handleQuickVerify(rec.ia_identifier, 'approved', true)
                                  }
                                  className="px-2.5 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white font-semibold text-[11px] flex items-center gap-1"
                                >
                                  <CheckCircle2 className="w-3.5 h-3.5" /> Approve & Publish
                                </button>
                              )}
                              {vStatus !== 'rejected' && (
                                <button
                                  onClick={() =>
                                    handleQuickVerify(rec.ia_identifier, 'rejected', false)
                                  }
                                  className="px-2.5 py-1.5 rounded-lg bg-rose-600/10 hover:bg-rose-600/20 text-rose-600 dark:text-rose-400 font-semibold text-[11px] flex items-center gap-1"
                                >
                                  <XCircle className="w-3.5 h-3.5" /> Reject
                                </button>
                              )}
                              {rec.movie_id && vStatus === 'approved' && (
                                <button
                                  onClick={() =>
                                    handleSetPreferredSource(rec.movie_id, 'internet_archive')
                                  }
                                  className="px-2.5 py-1.5 rounded-lg border border-sky-500/40 text-sky-600 dark:text-sky-400 hover:bg-sky-500/10 font-semibold text-[11px] flex items-center gap-1"
                                  title="Set Internet Archive MP4 as preferred stream source"
                                >
                                  <Layers className="w-3.5 h-3.5" /> Prefer IA
                                </button>
                              )}
                              <button
                                disabled={!canTransferCf}
                                onClick={() => handleCloudflareTransfer(rec.ia_identifier)}
                                className="px-2.5 py-1.5 rounded-lg border border-orange-500/40 text-orange-600 dark:text-orange-400 hover:bg-orange-500/10 disabled:opacity-35 font-semibold text-[11px] flex items-center gap-1"
                                title={
                                  canTransferCf
                                    ? 'Copy verified stream to Cloudflare Stream'
                                    : 'Requires Approved status + Redistribution permission'
                                }
                              >
                                <CloudUpload className="w-3.5 h-3.5" /> Copy to CF
                              </button>
                            </div>
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 3: CONTROLLED AUTO-DISCOVERY SYNC */}
      {activeTab === 'sync' && (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <div className="lg:col-span-5 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-6 space-y-4">
            <h2 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2">
              <RefreshCw className="w-5 h-5 text-sky-500" />
              Controlled Discovery Batch
            </h2>
            <p className="text-xs text-zinc-500 dark:text-zinc-400 leading-relaxed">
              Scans a small, rate-limited batch of Internet Archive feature films, validates playable full-length MP4 files, computes multi-factor TMDB matches, and queues new candidates in{' '}
              <code className="text-amber-500">pending_verification</code> for administrator approval.
            </p>

            <form onSubmit={handleRunDiscoverySync} className="space-y-4 pt-2">
              <div>
                <label className="block text-xs font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                  Target Collection
                </label>
                <select
                  value={syncCollection}
                  onChange={(e) => setSyncCollection(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
                >
                  {COLLECTIONS.map((c) => (
                    <option key={c.id} value={c.id}>
                      {c.label} ({c.id})
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label className="block text-xs font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                  Optional Keyword Filter
                </label>
                <input
                  type="text"
                  value={syncQuery}
                  onChange={(e) => setSyncQuery(e.target.value)}
                  placeholder="e.g., Hitchcock, Sherlock Holmes, 1950..."
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                  Batch Size (Max 10 per run to protect rate limits)
                </label>
                <input
                  type="number"
                  min={1}
                  max={10}
                  value={syncBatchSize}
                  onChange={(e) => setSyncBatchSize(Number(e.target.value))}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
                />
              </div>

              <button
                type="submit"
                disabled={syncRunning}
                className="w-full py-2.5 px-4 rounded-xl bg-sky-600 hover:bg-sky-500 text-white font-semibold text-sm transition flex items-center justify-center gap-2 disabled:opacity-50"
              >
                {syncRunning ? (
                  <>
                    <RefreshCw className="w-4 h-4 animate-spin" />
                    Scanning Internet Archive Batch...
                  </>
                ) : (
                  <>
                    <Sparkles className="w-4 h-4" />
                    Run Controlled Discovery Sync
                  </>
                )}
              </button>
            </form>
          </div>

          <div className="lg:col-span-7 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-6">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-4">
              Discovery Batch Execution Report
            </h3>
            {!syncReport ? (
              <div className="p-10 text-center text-xs text-zinc-500 border border-dashed border-zinc-200 dark:border-surface-800 rounded-xl">
                Run a discovery batch on the left to inspect newly queued movie candidates and TMDB confidence scores.
              </div>
            ) : (
              <div className="space-y-4">
                <div className="grid grid-cols-3 gap-3">
                  <div className="p-3 rounded-xl bg-zinc-50 dark:bg-surface-800">
                    <div className="text-[11px] text-zinc-500">Scanned</div>
                    <div className="text-xl font-bold text-zinc-900 dark:text-white">
                      {syncReport.scanned}
                    </div>
                  </div>
                  <div className="p-3 rounded-xl bg-emerald-500/10">
                    <div className="text-[11px] text-emerald-600 dark:text-emerald-400">
                      Queued for Verification
                    </div>
                    <div className="text-xl font-bold text-emerald-600 dark:text-emerald-400">
                      {syncReport.queued_for_verification}
                    </div>
                  </div>
                  <div className="p-3 rounded-xl bg-zinc-50 dark:bg-surface-800">
                    <div className="text-[11px] text-zinc-500">Duplicates Skipped</div>
                    <div className="text-xl font-bold text-zinc-900 dark:text-white">
                      {syncReport.skipped_duplicates}
                    </div>
                  </div>
                </div>

                <div className="space-y-2">
                  {(syncReport.discovered_items || []).map((d: any) => (
                    <div
                      key={d.ia_identifier}
                      className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 flex items-center justify-between text-xs"
                    >
                      <div>
                        <span className="font-bold text-zinc-900 dark:text-white">{d.title}</span>{' '}
                        <span className="text-zinc-400">({d.ia_identifier})</span>
                      </div>
                      <div className="flex items-center gap-2">
                        <span className="px-2 py-0.5 rounded bg-sky-500/10 text-sky-600 dark:text-sky-400 font-semibold">
                          TMDB Confidence: {d.tmdb_confidence}%
                        </span>
                        <span className="px-2 py-0.5 rounded bg-amber-500/15 text-amber-600 dark:text-amber-400 font-semibold">
                          {d.verification_status}
                        </span>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            )}
          </div>
        </div>
      )}

      {/* MODAL 1: INSPECT VIDEO FILES & INLINE MP4 PREVIEW */}
      {inspectItem && (
        <div className="fixed inset-0 z-50 bg-black/70 backdrop-blur-sm flex items-center justify-center p-4">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl max-w-4xl w-full max-h-[90vh] overflow-y-auto shadow-2xl">
            <div className="p-5 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
              <div>
                <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
                  Stream & File Inspector: {inspectItem.title}
                </h3>
                <p className="text-xs text-zinc-500">
                  Archive Identifier: <code>{inspectItem.identifier}</code>
                </p>
              </div>
              <button
                onClick={() => {
                  setInspectItem(null);
                  setPreviewVideoUrl(null);
                }}
                className="p-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800"
              >
                <X className="w-5 h-5 text-zinc-500" />
              </button>
            </div>

            <div className="p-5 space-y-5">
              {previewVideoUrl && (
                <div className="rounded-xl overflow-hidden bg-black aspect-video">
                  <video
                    key={previewVideoUrl}
                    src={previewVideoUrl}
                    controls
                    className="w-full h-full"
                  />
                </div>
              )}

              <div>
                <h4 className="text-xs font-bold uppercase tracking-wider text-zinc-500 mb-2">
                  Detected Video Files ({inspectItem.video_files.length})
                </h4>
                <div className="space-y-2">
                  {inspectItem.video_files.map((vf) => (
                    <div
                      key={vf.filename}
                      className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 flex flex-wrap items-center justify-between gap-2 text-xs"
                    >
                      <div>
                        <div className="font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                          {vf.filename}
                          {(vf.is_Full_Feature_Candidate || vf.is_full_movie_candidate) && (
                            <span className="px-2 py-0.5 rounded-full text-[10px] bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
                              Primary Full Movie
                            </span>
                          )}
                          {(vf.is_supplementary || vf.is_trailer_or_sample) && (
                            <span className="px-2 py-0.5 rounded-full text-[10px] bg-amber-500/15 text-amber-600 dark:text-amber-400">
                              Trailer / Sample
                            </span>
                          )}
                        </div>
                        <div className="text-zinc-500 mt-0.5">
                          Format: {vf.format} • Size: {formatBytes(vf.size_bytes)} • Duration:{' '}
                          {formatDuration(vf.duration_seconds)}
                          {vf.width && vf.height ? ` • ${vf.width}x${vf.height}` : ''}
                        </div>
                      </div>
                      <div className="flex items-center gap-2">
                        <button
                          onClick={() => setPreviewVideoUrl(vf.playback_url || vf.stream_url || null)}
                          className="px-3 py-1.5 rounded-lg bg-zinc-100 dark:bg-surface-800 hover:bg-zinc-200 text-zinc-800 dark:text-zinc-200 font-semibold"
                        >
                          Preview Stream
                        </button>
                        <button
                          onClick={() => {
                            const target = inspectItem;
                            setInspectItem(null);
                            handleOpenImportModal({
                              ...target,
                              primary_filename: vf.filename,
                            });
                          }}
                          className="px-3 py-1.5 rounded-lg bg-sky-600 hover:bg-sky-500 text-white font-semibold"
                        >
                          Select & Import
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* MODAL 2: MULTI-FACTOR TMDB MATCHING */}
      {matchingItem && (
        <div className="fixed inset-0 z-50 bg-black/70 backdrop-blur-sm flex items-center justify-center p-4">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl max-w-2xl w-full max-h-[88vh] overflow-y-auto shadow-2xl">
            <div className="p-5 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
              <div>
                <h3 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                  <Sparkles className="w-5 h-5 text-amber-500" />
                  TMDB Multi-Factor Matching
                </h3>
                <p className="text-xs text-zinc-500">
                  Matching "{matchingItem.title}" ({matchingItem.year || 'Unknown Year'}) by Title, Year, Director & Runtime
                </p>
              </div>
              <button
                onClick={() => setMatchingItem(null)}
                className="p-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800"
              >
                <X className="w-5 h-5 text-zinc-500" />
              </button>
            </div>

            <div className="p-5 space-y-4">
              {tmdbMatchLoading ? (
                <div className="py-12 text-center text-sm text-zinc-500">
                  <RefreshCw className="w-6 h-6 animate-spin mx-auto mb-2 text-amber-500" />
                  Scoring TMDB candidates across Title, Release Year, Director & Runtime...
                </div>
              ) : !tmdbMatches || tmdbMatches.candidates.length === 0 ? (
                <div className="py-8 text-center text-sm text-zinc-500">
                  No TMDB candidates found. You can still import this movie with a custom catalog ID.
                </div>
              ) : (
                <div className="space-y-3">
                  {tmdbMatches.candidates.map((cand) => (
                    <div
                      key={cand.tmdb_id}
                      className="p-4 rounded-xl border border-zinc-200 dark:border-surface-800 flex items-start justify-between gap-4"
                    >
                      <div className="space-y-1">
                        <div className="flex items-center gap-2">
                          <span className="font-bold text-sm text-zinc-900 dark:text-white">
                            {cand.tmdb_title || cand.matched_title} ({cand.tmdb_release_year || cand.matched_year || 'N/A'})
                          </span>
                          <span
                            className={`px-2 py-0.5 rounded-full text-[11px] font-bold ${
                              cand.confidence_score >= 85
                                ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                                : 'bg-amber-500/15 text-amber-600 dark:text-amber-400'
                            }`}
                          >
                            {cand.confidence_score}% Confidence
                          </span>
                        </div>
                        <div className="text-xs text-zinc-500">
                          TMDB ID: #{cand.tmdb_id}
                          {cand.tmdb_director || cand.matched_director
                            ? ` • Director: ${cand.tmdb_director || cand.matched_director}`
                            : ''}
                          {cand.tmdb_runtime_minutes || cand.matched_runtime
                            ? ` • Runtime: ${cand.tmdb_runtime_minutes || cand.matched_runtime}m`
                            : ''}
                        </div>
                        <div className="flex flex-wrap gap-1 pt-1">
                          {cand.match_reasons.map((r, i) => (
                            <span
                              key={i}
                              className="px-2 py-0.5 rounded bg-zinc-100 dark:bg-surface-800 text-[10px] text-zinc-600 dark:text-zinc-300"
                            >
                              {r}
                            </span>
                          ))}
                        </div>
                      </div>

                      <button
                        onClick={() => {
                          const item = matchingItem;
                          setMatchingItem(null);
                          handleOpenImportModal(item, cand.tmdb_id);
                        }}
                        className="px-3 py-2 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold shrink-0"
                      >
                        Use TMDB #{cand.tmdb_id}
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {/* MODAL 3: RIGHTS VERIFICATION & IMPORT APPROVAL */}
      {importModalItem && (
        <div className="fixed inset-0 z-50 bg-black/70 backdrop-blur-sm flex items-center justify-center p-4">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl max-w-2xl w-full max-h-[92vh] overflow-y-auto shadow-2xl">
            <div className="p-5 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
              <div>
                <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
                  Rights Verification & Hybrid Source Import
                </h3>
                <p className="text-xs text-zinc-500">
                  {importModalItem.title} (<code>{importModalItem.identifier}</code>)
                </p>
              </div>
              <button
                onClick={() => setImportModalItem(null)}
                className="p-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800"
              >
                <X className="w-5 h-5 text-zinc-500" />
              </button>
            </div>

            <form onSubmit={handleSubmitImport} className="p-5 space-y-4 text-xs">
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div>
                  <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Target Video File (MP4 Preferred)
                  </label>
                  <select
                    value={importForm.selected_filename}
                    onChange={(e) =>
                      setImportForm({ ...importForm, selected_filename: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                  >
                    {importModalItem.video_files.map((vf) => (
                      <option key={vf.filename} value={vf.filename}>
                        {vf.filename} ({formatBytes(vf.size_bytes)})
                      </option>
                    ))}
                  </select>
                </div>

                <div>
                  <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Linked TMDB / Catalog Movie ID (Optional)
                  </label>
                  <input
                    type="number"
                    value={importForm.tmdb_id}
                    onChange={(e) => setImportForm({ ...importForm, tmdb_id: e.target.value })}
                    placeholder="Leave blank to auto-match or assign safe ID"
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                  />
                </div>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div>
                  <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    License / Rights URL
                  </label>
                  <input
                    type="text"
                    value={importForm.license_url}
                    onChange={(e) => setImportForm({ ...importForm, license_url: e.target.value })}
                    placeholder="https://creativecommons.org/publicdomain/..."
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                  />
                </div>

                <div>
                  <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Rights Holder / Creator
                  </label>
                  <input
                    type="text"
                    value={importForm.rights_holder}
                    onChange={(e) =>
                      setImportForm({ ...importForm, rights_holder: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                  />
                </div>
              </div>

              <div>
                <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                  Copyright Statement
                </label>
                <input
                  type="text"
                  value={importForm.copyright_statement}
                  onChange={(e) =>
                    setImportForm({ ...importForm, copyright_statement: e.target.value })
                  }
                  placeholder="e.g., Public Domain Mark 1.0 / CC0"
                  className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                />
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div>
                  <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Verification Status
                  </label>
                  <select
                    value={importForm.verification_status}
                    onChange={(e) =>
                      setImportForm({ ...importForm, verification_status: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                  >
                    <option value="pending_verification">
                      Pending Verification (Safe Default - Not Publicly Streamed)
                    </option>
                    <option value="approved">Approved by Administrator (Eligible for Streaming)</option>
                    <option value="rejected">Rejected / Restricted</option>
                  </select>
                </div>

                <div>
                  <label className="block font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Geographic Restrictions
                  </label>
                  <input
                    type="text"
                    value={importForm.geographic_restrictions}
                    onChange={(e) =>
                      setImportForm({ ...importForm, geographic_restrictions: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-zinc-900 dark:text-white"
                  />
                </div>
              </div>

              <div className="p-3.5 rounded-xl bg-zinc-50 dark:bg-surface-800/70 space-y-2.5">
                <label className="flex items-center gap-2 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={importForm.commercial_use_permitted}
                    onChange={(e) =>
                      setImportForm({
                        ...importForm,
                        commercial_use_permitted: e.target.checked,
                      })
                    }
                    className="rounded"
                  />
                  <span className="font-medium text-zinc-800 dark:text-zinc-200">
                    Commercial streaming permitted under verified license
                  </span>
                </label>

                <label className="flex items-center gap-2 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={importForm.redistribution_permitted}
                    onChange={(e) =>
                      setImportForm({
                        ...importForm,
                        redistribution_permitted: e.target.checked,
                      })
                    }
                    className="rounded"
                  />
                  <span className="font-medium text-zinc-800 dark:text-zinc-200">
                    Redistribution / re-hosting permitted (required for optional Cloudflare Stream copy)
                  </span>
                </label>

                {importForm.verification_status === 'approved' && (
                  <>
                    <label className="flex items-center gap-2 cursor-pointer">
                      <input
                        type="checkbox"
                        checked={importForm.publish_after_approval}
                        onChange={(e) =>
                          setImportForm({
                            ...importForm,
                            publish_after_approval: e.target.checked,
                          })
                        }
                        className="rounded"
                      />
                      <span className="font-semibold text-emerald-600 dark:text-emerald-400">
                        Publish movie to live user catalog immediately after approval
                      </span>
                    </label>

                    <label className="flex items-center gap-2 cursor-pointer">
                      <input
                        type="checkbox"
                        checked={importForm.set_as_preferred_source}
                        onChange={(e) =>
                          setImportForm({
                            ...importForm,
                            set_as_preferred_source: e.target.checked,
                          })
                        }
                        className="rounded"
                      />
                      <span className="font-medium text-sky-600 dark:text-sky-400">
                        Set Internet Archive as preferred playback source (otherwise existing Cloudflare stream remains primary)
                      </span>
                    </label>
                  </>
                )}
              </div>

              <div className="flex items-center justify-end gap-3 pt-2">
                <button
                  type="button"
                  onClick={() => setImportModalItem(null)}
                  className="px-4 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 font-semibold text-zinc-700 dark:text-zinc-300"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={submittingImport}
                  className="px-5 py-2 rounded-xl bg-sky-600 hover:bg-sky-500 text-white font-semibold flex items-center gap-2 disabled:opacity-50"
                >
                  {submittingImport ? (
                    <RefreshCw className="w-4 h-4 animate-spin" />
                  ) : (
                    <ShieldCheck className="w-4 h-4" />
                  )}
                  Save Rights & Import Source
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Unified 13-Category Multimedia Platform Suite (Parts 20, 21 & 22) */}
      <MultimediaExpansionSuite />
    </div>
  );
}
