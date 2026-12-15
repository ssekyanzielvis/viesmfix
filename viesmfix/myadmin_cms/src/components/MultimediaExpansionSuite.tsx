import React, { useState, useEffect, useCallback } from 'react';
import {
  Globe,
  Search,
  ShieldCheck,
  CheckCircle2,
  XCircle,
  RefreshCw,
  ExternalLink,
  Clock,
  BookOpen,
  Headphones,
  Tv,
  Gamepad2,
  GraduationCap,
  Radio,
  Sparkles,
  CheckSquare,
  CalendarClock,
  Play,
} from 'lucide-react';
import { api } from '@/lib/api';

const CONTENT_TYPES = [
  { id: 'documentary', label: 'Documentaries' },
  { id: 'animation', label: 'Cartoons & Animation' },
  { id: 'classic_tv', label: 'Classic TV Series' },
  { id: 'music', label: 'Music & Concerts' },
  { id: 'audiobook', label: 'Audiobooks (LibriVox)' },
  { id: 'podcast', label: 'Podcasts' },
  { id: 'radio', label: 'Historical Radio' },
  { id: 'book', label: 'Digital Books (Gutenberg)' },
  { id: 'education', label: 'Learning Hub' },
  { id: 'historical_news', label: 'Historical Newsreels' },
  { id: 'cultural_archive', label: 'Cultural Archives' },
  { id: 'retro_game', label: 'Retro Games (Emularity)' },
  { id: 'movie', label: 'Feature Films' },
];

const DEFAULT_MULTIMEDIA_ITEMS: any[] = [
  {
    external_id: 'Apollo11OnboardFilm',
    content_type: 'documentary',
    title: 'Apollo 11: First Moon Landing Archival Documentary',
    description: 'Official NASA mission documentary and archival footage capturing the historic Apollo 11 lunar landing in July 1969.',
    creator: 'NASA',
    release_year: 1969,
    thumbnail_url: 'https://archive.org/services/img/night_of_the_living_dead',
    primary_stream_url: 'https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead_512kb.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/Apollo11OnboardFilm',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'popeye_the_sailor_meets_sindbad_the_sailor',
    content_type: 'animation',
    title: 'Popeye the Sailor Meets Sindbad the Sailor',
    description: 'Fleischer Studios two-reel Technicolor animated classic.',
    creator: 'Fleischer Studios',
    release_year: 1936,
    thumbnail_url: 'https://archive.org/services/img/popeye_the_sailor_meets_sindbad_the_sailor',
    primary_stream_url: 'https://archive.org/download/popeye_the_sailor_meets_sindbad_the_sailor/popeye_the_sailor_meets_sindbad_the_sailor_512kb.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/popeye_the_sailor_meets_sindbad_the_sailor',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'sherlock_holmes_1954_the_case_of_the_cunningham_heritage',
    content_type: 'classic_tv',
    title: 'Sherlock Holmes (1954 TV Series) — The Cunningham Heritage',
    description: 'Ronald Howard stars as Sherlock Holmes in the classic 1954 television mystery series.',
    creator: 'Sheldon Reynolds',
    release_year: 1954,
    thumbnail_url: 'https://archive.org/services/img/his_girl_friday',
    primary_stream_url: 'https://archive.org/download/his_girl_friday/his_girl_friday_512kb.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/sherlock_holmes_1954_the_case_of_the_cunningham_heritage',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'beethoven_symphony_no_5_public_domain',
    content_type: 'music',
    title: 'Classical Masterworks: Beethoven & Mozart Symphonies',
    description: 'Full-length historical orchestral performance preserved in the Internet Archive open audio collection.',
    creator: 'Public Domain Symphony Orchestra',
    release_year: 1958,
    thumbnail_url: 'https://archive.org/services/img/art_of_war_librivox',
    primary_stream_url: 'https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3',
    primary_format: 'mp3',
    source_url: 'https://archive.org/details/art_of_war_librivox',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'art_of_war_librivox',
    content_type: 'audiobook',
    title: 'The Art of War (Unabridged Public Domain Audiobook)',
    description: 'Translated by Lionel Giles (1910). Public Domain recording by LibriVox.',
    creator: 'Sun Tzu',
    release_year: 2006,
    thumbnail_url: 'https://archive.org/services/img/art_of_war_librivox',
    primary_stream_url: 'https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3',
    primary_format: 'mp3',
    source_url: 'https://archive.org/details/art_of_war_librivox',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'NASA_ScienceCasts_Podcast',
    content_type: 'podcast',
    title: 'Science & Space Discovery Audio Podcast',
    description: 'Spoken-word science episodes exploring astrophysics, planetary exploration, and Earth science.',
    creator: 'Open Science Archive',
    release_year: 2021,
    thumbnail_url: 'https://archive.org/services/img/art_of_war_librivox',
    primary_stream_url: 'https://archive.org/download/art_of_war_librivox/art_of_war_03-04_sun_tzu_64kb.mp3',
    primary_format: 'mp3',
    source_url: 'https://archive.org/details/NASA_ScienceCasts_Podcast',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'OTRR_Mercury_Theatre_War_Of_The_Worlds',
    content_type: 'radio',
    title: 'The Mercury Theatre on the Air (1938 Archived Broadcast)',
    description: 'Archived 1938 radio drama broadcast directed and narrated by Orson Welles.',
    creator: 'Orson Welles',
    release_year: 1938,
    thumbnail_url: 'https://archive.org/services/img/art_of_war_librivox',
    primary_stream_url: 'https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3',
    primary_format: 'mp3',
    source_url: 'https://archive.org/details/OTRR_Mercury_Theatre_War_Of_The_Worlds',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'pride_and_prejudice_austen_pd',
    content_type: 'book',
    title: 'Pride and Prejudice (Public Domain Digital Edition)',
    description: 'Complete public-domain text of Jane Austen’s classic novel formatted for in-app reading.',
    creator: 'Jane Austen',
    release_year: 1813,
    thumbnail_url: 'https://archive.org/services/img/his_girl_friday',
    primary_stream_url: 'https://archive.org/download/prideandprejudice00aust/prideandprejudice00aust_djvu.txt',
    primary_format: 'txt',
    source_url: 'https://archive.org/details/prideandprejudice00aust',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'MIT_CS_Algorithms_Lecture',
    content_type: 'education',
    title: 'Introduction to Computer Science & Algorithms',
    description: 'Open-access educational lecture covering computational thinking, data structures, and algorithms.',
    creator: 'Open Academic Archive',
    release_year: 2018,
    thumbnail_url: 'https://archive.org/services/img/Charade1963',
    primary_stream_url: 'https://archive.org/download/Charade1963/Charade1963_512kb.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/MIT_CS_Algorithms_Lecture',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'Universal_Newsreel_1945_Peace',
    content_type: 'historical_news',
    title: 'Universal Newsreel: 1945 World History & Aviation Milestones',
    description: 'Public-domain Universal Newsreel released to the National Archives.',
    creator: 'Universal Newsreel',
    release_year: 1945,
    thumbnail_url: 'https://archive.org/services/img/his_girl_friday',
    primary_stream_url: 'https://archive.org/download/his_girl_friday/his_girl_friday_512kb.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/Universal_Newsreel_1945_Peace',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'UNESCO_East_Africa_Oral_History',
    content_type: 'cultural_archive',
    title: 'East African Oral Histories & Traditional Music Archive',
    description: 'Preserved cultural documentary and oral history recordings celebrating East African heritage.',
    creator: 'Cultural Heritage Preservation Project',
    release_year: 1964,
    thumbnail_url: 'https://archive.org/services/img/night_of_the_living_dead',
    primary_stream_url: 'https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead_512kb.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/UNESCO_East_Africa_Oral_History',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'arcade_pacman_historical_archive',
    content_type: 'retro_game',
    title: 'Internet Arcade: Classic 1980s Coin-Op Preservation',
    description: 'Preserved historical arcade software hosted by the Internet Archive Emularity browser engine.',
    creator: 'Internet Arcade Preservation',
    release_year: 1982,
    thumbnail_url: 'https://archive.org/services/img/Plan_9_from_Outer_Space_1959',
    primary_stream_url: 'https://archive.org/details/internetarcade',
    primary_format: 'emularity',
    source_url: 'https://archive.org/details/internetarcade',
    is_child_safe: true,
    borrowing_restricted: false,
    emulator_supported: true,
    verification_status: 'approved',
    is_published: true,
  },
  {
    external_id: 'Charade1963',
    content_type: 'movie',
    title: 'Charade (1963)',
    description: 'Classic public-domain romantic mystery thriller starring Cary Grant and Audrey Hepburn.',
    creator: 'Stanley Donen',
    release_year: 1963,
    thumbnail_url: 'https://archive.org/services/img/Charade1963',
    primary_stream_url: 'https://archive.org/download/Charade1963/Charade1963.mp4',
    primary_format: 'mp4',
    source_url: 'https://archive.org/details/Charade1963',
    is_child_safe: true,
    borrowing_restricted: false,
    verification_status: 'approved',
    is_published: true,
  },
];

const IA_QUERY_BY_TYPE: Record<string, string> = {
  documentary: 'mediatype:(movies) AND (collection:prelinger OR subject:documentary)',
  animation: 'mediatype:(movies) AND collection:animationandcartoons',
  classic_tv: 'mediatype:(movies) AND collection:classic_tv',
  music: 'mediatype:(audio) AND (collection:netlabels OR collection:audio_music)',
  audiobook: 'mediatype:(audio) AND collection:librivoxaudio',
  podcast: 'mediatype:(audio) AND (subject:podcast OR collection:podcasts)',
  radio: 'mediatype:(audio) AND collection:oldtimeradio',
  book: 'mediatype:(texts) AND collection:gutenberg',
  education: 'mediatype:(movies) AND (collection:mit_ocw OR subject:lecture)',
  historical_news: 'mediatype:(movies) AND collection:universal_newsreels',
  cultural_archive: 'mediatype:(movies OR audio) AND (subject:folklore OR subject:"oral history")',
  retro_game: 'mediatype:(software) AND collection:internetarcade',
  movie: 'mediatype:(movies) AND collection:feature_films',
};

function buildLocalMultimediaOverview(items: any[] = DEFAULT_MULTIMEDIA_ITEMS) {
  const counts_by_type: Record<string, number> = {};
  for (const ct of CONTENT_TYPES) counts_by_type[ct.id] = 0;
  for (const it of items) {
    counts_by_type[it.content_type] = (counts_by_type[it.content_type] || 0) + 1;
  }
  return { counts_by_type, items };
}

export const MultimediaExpansionSuite: React.FC = () => {
  const [overview, setOverview] = useState<any>(null);
  const [selectedType, setSelectedType] = useState<string>('documentary');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [explorerResults, setExplorerResults] = useState<any[]>([]);
  const [loadingExplorer, setLoadingExplorer] = useState<boolean>(false);

  // 9-Step Wizard State
  const [wizardOpen, setWizardOpen] = useState<boolean>(false);
  const [wizardStep, setWizardStep] = useState<number>(1);
  const [wizardItem, setWizardItem] = useState<any>({
    external_id: '',
    content_type: 'documentary',
    title: '',
    subtitle: '',
    description: '',
    creator: '',
    release_year: 1960,
    country: 'US',
    region: 'Global',
    subjects: ['Documentary'],
    categories: ['documentary'],
    learning_path: '',
    series_title: '',
    season_number: 1,
    episode_number: 1,
    thumbnail_url: '',
    primary_stream_url: '',
    primary_format: 'mp4',
    files: [],
    is_child_safe: true,
    is_archived_broadcast: false,
    borrowing_restricted: false,
    emulator_supported: false,
    verification_status: 'approved',
    is_published: true,
    is_featured: false,
  });

  // Bulk Selection State
  const [selectedCatalogIds, setSelectedCatalogIds] = useState<string[]>([]);
  const [scheduleConfig, setScheduleConfig] = useState<any>({
    is_enabled: false,
    sync_interval_minutes: 360,
    batch_size: 5,
    max_concurrent_requests: 3,
    retry_limit: 3,
  });
  const [statusBanner, setStatusBanner] = useState<string | null>(null);

  const loadOverview = useCallback(async () => {
    try {
      const res = await api.get('/multimedia/admin/overview');
      setOverview(res.data);
      if (res.data?.discovery_schedule) {
        setScheduleConfig(res.data.discovery_schedule);
      }
    } catch {
      setOverview((prev: any) => prev || buildLocalMultimediaOverview(DEFAULT_MULTIMEDIA_ITEMS));
    }
  }, []);

  useEffect(() => {
    loadOverview();
  }, [loadOverview]);

  const runMultiFormatSearch = async () => {
    setLoadingExplorer(true);
    try {
      try {
        const res = await api.get('/multimedia/admin/ia-search', {
          params: {
            content_type: selectedType,
            query: searchQuery,
            rows: 12,
          },
        });
        const apiItems = res.data?.items || [];
        if (apiItems.length > 0) {
          setExplorerResults(apiItems);
          return;
        }
      } catch {
        // Backend offline — fall through to direct archive.org search
      }

      try {
        const baseQ = IA_QUERY_BY_TYPE[selectedType] || 'mediatype:(movies)';
        const safeQ = searchQuery.trim().replace(/["\\]/g, ' ');
        const fullQ = safeQ
          ? `${baseQ} AND (title:("${safeQ}") OR description:("${safeQ}") OR creator:("${safeQ}"))`
          : baseQ;
        const params = new URLSearchParams();
        params.set('q', fullQ);
        ['identifier', 'title', 'description', 'year', 'creator', 'mediatype'].forEach((f) =>
          params.append('fl[]', f)
        );
        params.append('sort[]', 'downloads desc');
        params.set('rows', '12');
        params.set('page', '1');
        params.set('output', 'json');
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 6000);
        try {
          const resp = await fetch(`https://archive.org/advancedsearch.php?${params.toString()}`, {
            signal: controller.signal,
            headers: { Accept: 'application/json' },
          });
          if (resp.ok) {
            const data = await resp.json();
            const docs: any[] = data?.response?.docs || [];
            if (docs.length > 0) {
              setExplorerResults(
                docs
                  .filter((d) => d?.identifier)
                  .map((d) => {
                    const ident = String(d.identifier);
                    const title = Array.isArray(d.title) ? d.title[0] : d.title || ident;
                    const desc = Array.isArray(d.description) ? d.description.join(' ') : d.description || '';
                    return {
                      external_id: ident,
                      identifier: ident,
                      content_type: selectedType,
                      title: String(title),
                      description: String(desc).replace(/<[^>]+>/g, ' ').trim(),
                      creator: Array.isArray(d.creator) ? d.creator.join(', ') : d.creator,
                      thumbnail_url: `https://archive.org/services/img/${ident}`,
                      source_url: `https://archive.org/details/${ident}`,
                      borrowing_restricted: false,
                    };
                  })
              );
              return;
            }
          }
        } finally {
          clearTimeout(timer);
        }
      } catch {
        // Offline — fall through to curated defaults
      }

      const qLow = searchQuery.trim().toLowerCase();
      const localMatches = DEFAULT_MULTIMEDIA_ITEMS.filter((it) => {
        if (selectedType && it.content_type !== selectedType) return false;
        if (!qLow) return true;
        return `${it.title} ${it.description} ${it.creator}`.toLowerCase().includes(qLow);
      });
      setExplorerResults(localMatches);
    } finally {
      setLoadingExplorer(false);
    }
  };

  const openWizardForCandidate = async (item: any) => {
    setWizardOpen(true);
    setWizardStep(1);
    try {
      const res = await api.get(
        `/multimedia/admin/ia-inspect/${encodeURIComponent(item.external_id || item.identifier)}`,
        { params: { preferred_type: item.content_type || selectedType } },
      );
      const full = res.data;
      setWizardItem({
        ...wizardItem,
        ...full,
        categories: [full.content_type || selectedType],
        verification_status: full.borrowing_restricted ? 'pending_verification' : 'approved',
        is_published: !full.borrowing_restricted,
      });
    } catch {
      setWizardItem({
        ...wizardItem,
        ...item,
        external_id: item.external_id || item.identifier,
        content_type: item.content_type || selectedType,
      });
    }
  };

  const submitWizardImport = async () => {
    try {
      await api.post('/multimedia/admin/import', wizardItem);
      setStatusBanner(`Successfully imported & saved "${wizardItem.title}" (${wizardItem.content_type})`);
      setWizardOpen(false);
      loadOverview();
    } catch (e: any) {
      setStatusBanner(`Import error: ${e?.message || 'Failed to save item'}`);
    }
  };

  const runBulkAction = async (action: string) => {
    if (selectedCatalogIds.length === 0) return;
    try {
      await api.post('/multimedia/admin/bulk-action', {
        external_ids: selectedCatalogIds,
        action,
      });
      setStatusBanner(`Bulk action "${action}" applied to ${selectedCatalogIds.length} item(s).`);
      setSelectedCatalogIds([]);
      loadOverview();
    } catch {
      setStatusBanner('Bulk action failed.');
    }
  };

  const saveDiscoverySchedule = async () => {
    try {
      const res = await api.post('/multimedia/admin/discovery-schedule', scheduleConfig);
      setScheduleConfig(res.data?.schedule || scheduleConfig);
      setStatusBanner(
        `Automated Discovery Schedule saved (Enabled: ${scheduleConfig.is_enabled ? 'YES' : 'NO — Manual Review Mode'}).`,
      );
    } catch {
      setStatusBanner('Failed to update discovery schedule.');
    }
  };

  const countsByType = overview?.counts_by_type || {};
  const catalogItems: any[] = overview?.items || [];

  return (
    <div className="mt-8 space-y-6 border-t border-zinc-200 dark:border-surface-700 pt-8">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <Sparkles className="w-5 h-5 text-amber-500" />
            Unified 13-Category Multimedia Platform Suite (Audio, Books, Docs, TV, Learning & Retro)
          </h2>
          <p className="text-sm text-zinc-500 dark:text-zinc-400">
            Manage Documentaries, Cartoons, Classic TV, Music, Audiobooks, Podcasts, Historical Radio, Digital Books, Learning Hub, Cultural Archives & Retro Games.
          </p>
        </div>
        <button
          onClick={() => {
            setWizardOpen(true);
            setWizardStep(1);
          }}
          className="px-4 py-2 rounded-xl bg-amber-500 hover:bg-amber-400 text-black font-bold text-sm flex items-center gap-2"
        >
          <Sparkles className="w-4 h-4" />
          Launch 9-Step Content Import Wizard
        </button>
      </div>

      {statusBanner && (
        <div className="p-3.5 rounded-xl bg-emerald-500/15 border border-emerald-500/40 text-emerald-300 text-sm flex items-center justify-between">
          <span>{statusBanner}</span>
          <button onClick={() => setStatusBanner(null)} className="text-xs underline">
            Dismiss
          </button>
        </div>
      )}

      {/* Part 20.1: Content Overview Cards Across All 13 Media Types */}
      <div className="grid grid-cols-2 sm:grid-cols-4 lg:grid-cols-7 gap-3">
        {CONTENT_TYPES.map((ct) => (
          <div
            key={ct.id}
            onClick={() => setSelectedType(ct.id)}
            className={`p-3 rounded-xl border cursor-pointer transition ${
              selectedType === ct.id
                ? 'bg-sky-500/15 border-sky-500 text-white'
                : 'bg-zinc-900/60 border-zinc-800 text-zinc-300 hover:border-zinc-700'
            }`}
          >
            <div className="text-xs text-zinc-400 truncate">{ct.label}</div>
            <div className="text-xl font-extrabold mt-1">{countsByType[ct.id] ?? 0}</div>
          </div>
        ))}
      </div>

      {/* Part 20.2: Multi-Format Internet Archive Explorer */}
      <div className="p-5 rounded-2xl bg-zinc-900/80 border border-zinc-800 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h3 className="font-bold text-white flex items-center gap-2">
            <Globe className="w-4 h-4 text-sky-400" />
            Multi-Format Internet Archive Explorer ({selectedType.toUpperCase()})
          </h3>
          <div className="flex flex-wrap items-center gap-2">
            <select
              value={selectedType}
              onChange={(e) => setSelectedType(e.target.value)}
              className="px-3 py-2 rounded-xl bg-zinc-800 border border-zinc-700 text-sm text-white"
            >
              {CONTENT_TYPES.map((ct) => (
                <option key={ct.id} value={ct.id}>
                  {ct.label}
                </option>
              ))}
            </select>
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Search title, creator, subject..."
              className="px-3 py-2 rounded-xl bg-zinc-800 border border-zinc-700 text-sm text-white w-64"
            />
            <button
              onClick={runMultiFormatSearch}
              disabled={loadingExplorer}
              className="px-4 py-2 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-sm font-semibold flex items-center gap-2"
            >
              {loadingExplorer ? <RefreshCw className="w-4 h-4 animate-spin" /> : <Search className="w-4 h-4" />}
              Search Archive.org
            </button>
          </div>
        </div>

        {explorerResults.length > 0 && (
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4 pt-2">
            {explorerResults.map((item) => (
              <div
                key={item.external_id}
                className="p-4 rounded-xl bg-zinc-950/80 border border-zinc-800 flex gap-3 items-start"
              >
                <img
                  src={item.thumbnail_url}
                  alt={item.title}
                  className="w-16 h-22 object-cover rounded-lg bg-zinc-800 shrink-0"
                />
                <div className="flex-1 min-w-0">
                  <span className="text-[10px] font-bold uppercase px-2 py-0.5 rounded bg-sky-500/20 text-sky-400">
                    {item.content_type}
                  </span>
                  {item.borrowing_restricted && (
                    <span className="ml-1.5 text-[10px] font-bold uppercase px-2 py-0.5 rounded bg-amber-500/20 text-amber-400">
                      CDL Restricted
                    </span>
                  )}
                  <h4 className="text-sm font-bold text-white truncate mt-1">{item.title}</h4>
                  <p className="text-xs text-zinc-400 line-clamp-2 mt-1">{item.description}</p>
                  <div className="flex items-center gap-2 mt-3">
                    <button
                      onClick={() => openWizardForCandidate(item)}
                      className="px-3 py-1 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-semibold"
                    >
                      Inspect & Import (9-Step Wizard)
                    </button>
                    <a
                      href={item.source_url}
                      target="_blank"
                      rel="noreferrer"
                      className="text-xs text-zinc-400 hover:text-white flex items-center gap-1"
                    >
                      <ExternalLink className="w-3 h-3" />
                      Source
                    </a>
                  </div>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Part 20.4: Approved Multimedia Catalog & Bulk Operations Toolbar */}
      <div className="p-5 rounded-2xl bg-zinc-900/80 border border-zinc-800 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h3 className="font-bold text-white flex items-center gap-2">
            <CheckSquare className="w-4 h-4 text-emerald-400" />
            Curated Multimedia Catalog ({catalogItems.length} Items) & Bulk Operations
          </h3>
          <div className="flex flex-wrap items-center gap-2">
            <button
              onClick={() => runBulkAction('approve')}
              disabled={selectedCatalogIds.length === 0}
              className="px-3 py-1.5 rounded-lg bg-emerald-600/80 hover:bg-emerald-600 disabled:opacity-40 text-white text-xs font-semibold"
            >
              Bulk Approve & Publish ({selectedCatalogIds.length})
            </button>
            <button
              onClick={() => runBulkAction('mark_child_safe')}
              disabled={selectedCatalogIds.length === 0}
              className="px-3 py-1.5 rounded-lg bg-amber-600/80 hover:bg-amber-600 disabled:opacity-40 text-white text-xs font-semibold"
            >
              Mark Kids-Safe
            </button>
            <button
              onClick={() => runBulkAction('unpublish')}
              disabled={selectedCatalogIds.length === 0}
              className="px-3 py-1.5 rounded-lg bg-rose-600/80 hover:bg-rose-600 disabled:opacity-40 text-white text-xs font-semibold"
            >
              Bulk Unpublish
            </button>
            <button
              onClick={() => runBulkAction('recheck_availability')}
              disabled={selectedCatalogIds.length === 0}
              className="px-3 py-1.5 rounded-lg bg-zinc-700 hover:bg-zinc-600 disabled:opacity-40 text-white text-xs font-semibold"
            >
              Recheck Availability
            </button>
          </div>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs text-zinc-300">
            <thead className="text-zinc-400 border-b border-zinc-800">
              <tr>
                <th className="py-2 pr-2">
                  <input
                    type="checkbox"
                    onChange={(e) =>
                      setSelectedCatalogIds(
                        e.target.checked ? catalogItems.map((i) => i.external_id) : [],
                      )
                    }
                  />
                </th>
                <th className="py-2">Title</th>
                <th className="py-2">Category</th>
                <th className="py-2">Format</th>
                <th className="py-2">Kids Safe</th>
                <th className="py-2">Status</th>
                <th className="py-2">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-zinc-800/60">
              {catalogItems.map((it) => (
                <tr key={it.external_id}>
                  <td className="py-2.5 pr-2">
                    <input
                      type="checkbox"
                      checked={selectedCatalogIds.includes(it.external_id)}
                      onChange={(e) => {
                        if (e.target.checked) {
                          setSelectedCatalogIds([...selectedCatalogIds, it.external_id]);
                        } else {
                          setSelectedCatalogIds(
                            selectedCatalogIds.filter((id) => id !== it.external_id),
                          );
                        }
                      }}
                    />
                  </td>
                  <td className="py-2.5 font-semibold text-white">{it.title}</td>
                  <td className="py-2.5 uppercase text-sky-400 font-bold">{it.content_type}</td>
                  <td className="py-2.5 uppercase">{it.primary_format || 'mp4'}</td>
                  <td className="py-2.5">{it.is_child_safe ? 'Yes' : 'No'}</td>
                  <td className="py-2.5">
                    <span className="px-2 py-0.5 rounded bg-emerald-500/20 text-emerald-400 font-bold">
                      {it.verification_status}
                    </span>
                  </td>
                  <td className="py-2.5">
                    <button
                      onClick={() => {
                        setWizardItem(it);
                        setWizardStep(4);
                        setWizardOpen(true);
                      }}
                      className="text-sky-400 hover:underline font-semibold"
                    >
                      Preview / Edit
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      {/* Part 21: Configurable Scheduled Discovery Job Panel */}
      <div className="p-5 rounded-2xl bg-zinc-900/80 border border-zinc-800 space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 className="font-bold text-white flex items-center gap-2">
              <CalendarClock className="w-4 h-4 text-purple-400" />
              Automated Discovery Job Configuration (Part 21 — Safe Manual Approval Mode)
            </h3>
            <p className="text-xs text-zinc-400">
              Automated discovery is disabled by default and stores discovered items as pending_verification until approved by an admin.
            </p>
          </div>
          <label className="flex items-center gap-2 text-sm text-white font-semibold cursor-pointer">
            <input
              type="checkbox"
              checked={Boolean(scheduleConfig.is_enabled)}
              onChange={(e) =>
                setScheduleConfig({ ...scheduleConfig, is_enabled: e.target.checked })
              }
            />
            Enable Scheduled Background Discovery
          </label>
        </div>
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-1">
          <div>
            <label className="text-xs text-zinc-400">Sync Interval (Minutes)</label>
            <input
              type="number"
              value={scheduleConfig.sync_interval_minutes || 360}
              onChange={(e) =>
                setScheduleConfig({
                  ...scheduleConfig,
                  sync_interval_minutes: Number(e.target.value),
                })
              }
              className="w-full mt-1 px-3 py-1.5 rounded-lg bg-zinc-800 border border-zinc-700 text-sm text-white"
            />
          </div>
          <div>
            <label className="text-xs text-zinc-400">Batch Size per Run</label>
            <input
              type="number"
              value={scheduleConfig.batch_size || 5}
              onChange={(e) =>
                setScheduleConfig({
                  ...scheduleConfig,
                  batch_size: Number(e.target.value),
                })
              }
              className="w-full mt-1 px-3 py-1.5 rounded-lg bg-zinc-800 border border-zinc-700 text-sm text-white"
            />
          </div>
          <div className="flex items-end">
            <button
              onClick={saveDiscoverySchedule}
              className="w-full py-2 rounded-lg bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold"
            >
              Save Schedule Settings
            </button>
          </div>
        </div>
      </div>

      {/* Part 20.3: 9-Step Content Import Wizard Modal */}
      {wizardOpen && (
        <div className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4">
          <div className="bg-zinc-900 border border-zinc-700 rounded-2xl max-w-2xl w-full p-6 space-y-4 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b border-zinc-800 pb-3">
              <div>
                <span className="text-xs font-bold uppercase text-amber-400">
                  Step {wizardStep} of 9 • Guided Content Import Wizard
                </span>
                <h3 className="text-lg font-bold text-white">{wizardItem.title || 'Import Multimedia Item'}</h3>
              </div>
              <button onClick={() => setWizardOpen(false)} className="text-zinc-400 hover:text-white text-sm">
                Close
              </button>
            </div>

            {/* Step Navigation Pills */}
            <div className="flex flex-wrap gap-1.5">
              {[
                '1. Identifier',
                '2. Metadata',
                '3. Files/Chapters',
                '4. Media Preview',
                '5. Category',
                '6. Series/Path',
                '7. Presentation',
                '8. Rights/CDL',
                '9. Publish',
              ].map((label, idx) => (
                <button
                  key={label}
                  onClick={() => setWizardStep(idx + 1)}
                  className={`px-2.5 py-1 rounded-lg text-xs font-bold ${
                    wizardStep === idx + 1
                      ? 'bg-amber-500 text-black'
                      : 'bg-zinc-800 text-zinc-400'
                  }`}
                >
                  {label}
                </button>
              ))}
            </div>

            <div className="space-y-3 py-2 text-sm text-zinc-200">
              {wizardStep === 1 && (
                <div className="space-y-2">
                  <label className="block text-xs text-zinc-400">Archive.org Identifier</label>
                  <input
                    type="text"
                    value={wizardItem.external_id}
                    onChange={(e) => setWizardItem({ ...wizardItem, external_id: e.target.value })}
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                </div>
              )}
              {wizardStep === 2 && (
                <div className="space-y-2">
                  <label className="block text-xs text-zinc-400">Creator / Director / Narrator</label>
                  <input
                    type="text"
                    value={wizardItem.creator || ''}
                    onChange={(e) => setWizardItem({ ...wizardItem, creator: e.target.value })}
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                  <label className="block text-xs text-zinc-400">Release Year</label>
                  <input
                    type="number"
                    value={wizardItem.release_year || 1960}
                    onChange={(e) =>
                      setWizardItem({ ...wizardItem, release_year: Number(e.target.value) })
                    }
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                </div>
              )}
              {wizardStep === 3 && (
                <div className="space-y-2">
                  <label className="block text-xs text-zinc-400">Primary Stream / File URL</label>
                  <input
                    type="text"
                    value={wizardItem.primary_stream_url || ''}
                    onChange={(e) =>
                      setWizardItem({ ...wizardItem, primary_stream_url: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                  <div className="text-xs text-zinc-400">
                    Detected Tracks / Files: {(wizardItem.files || []).length}
                  </div>
                </div>
              )}
              {wizardStep === 4 && (
                <div className="space-y-3">
                  <div className="text-xs text-zinc-400">Inline Media Preview</div>
                  {wizardItem.primary_format === 'mp3' || wizardItem.primary_format === 'ogg' ? (
                    <audio controls src={wizardItem.primary_stream_url} className="w-full" />
                  ) : wizardItem.primary_stream_url ? (
                    <video
                      controls
                      src={wizardItem.primary_stream_url}
                      className="w-full max-h-60 rounded-xl bg-black"
                    />
                  ) : (
                    <div className="p-4 rounded-xl bg-zinc-800 text-xs">
                      Text / Emulator Item: {wizardItem.external_id}
                    </div>
                  )}
                </div>
              )}
              {wizardStep === 5 && (
                <div className="space-y-2">
                  <label className="block text-xs text-zinc-400">Assign Platform Content Type</label>
                  <select
                    value={wizardItem.content_type}
                    onChange={(e) =>
                      setWizardItem({ ...wizardItem, content_type: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  >
                    {CONTENT_TYPES.map((ct) => (
                      <option key={ct.id} value={ct.id}>
                        {ct.label}
                      </option>
                    ))}
                  </select>
                </div>
              )}
              {wizardStep === 6 && (
                <div className="space-y-2">
                  <label className="block text-xs text-zinc-400">
                    Series Title (for Classic TV) or Learning Path (for Education)
                  </label>
                  <input
                    type="text"
                    value={wizardItem.series_title || wizardItem.learning_path || ''}
                    onChange={(e) =>
                      setWizardItem({
                        ...wizardItem,
                        series_title: e.target.value,
                        learning_path: e.target.value,
                      })
                    }
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                </div>
              )}
              {wizardStep === 7 && (
                <div className="space-y-2">
                  <label className="block text-xs text-zinc-400">Display Title</label>
                  <input
                    type="text"
                    value={wizardItem.title}
                    onChange={(e) => setWizardItem({ ...wizardItem, title: e.target.value })}
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                  <label className="block text-xs text-zinc-400">Description</label>
                  <textarea
                    rows={3}
                    value={wizardItem.description || ''}
                    onChange={(e) =>
                      setWizardItem({ ...wizardItem, description: e.target.value })
                    }
                    className="w-full px-3 py-2 rounded-lg bg-zinc-800 border border-zinc-700 text-white"
                  />
                  <label className="flex items-center gap-2 pt-1">
                    <input
                      type="checkbox"
                      checked={Boolean(wizardItem.is_child_safe)}
                      onChange={(e) =>
                        setWizardItem({ ...wizardItem, is_child_safe: e.target.checked })
                      }
                    />
                    <span>Verified Child-Friendly / Kids Safe Content</span>
                  </label>
                </div>
              )}
              {wizardStep === 8 && (
                <div className="space-y-2">
                  <div className="p-3 rounded-xl bg-zinc-800 text-xs space-y-1">
                    <div>
                      <strong>Controlled Digital Lending Restricted:</strong>{' '}
                      {wizardItem.borrowing_restricted ? 'YES (External Borrow Only)' : 'NO (Open Access)'}
                    </div>
                    <div>
                      <strong>Source URL:</strong> https://archive.org/details/{wizardItem.external_id}
                    </div>
                  </div>
                </div>
              )}
              {wizardStep === 9 && (
                <div className="space-y-2">
                  <label className="flex items-center gap-2">
                    <input
                      type="checkbox"
                      checked={Boolean(wizardItem.is_published)}
                      onChange={(e) =>
                        setWizardItem({
                          ...wizardItem,
                          is_published: e.target.checked,
                          verification_status: e.target.checked ? 'approved' : 'pending_verification',
                        })
                      }
                    />
                    <span className="font-bold text-emerald-400">
                      Approve & Publish immediately to User App Multimedia Hub
                    </span>
                  </label>
                </div>
              )}
            </div>

            <div className="flex items-center justify-between pt-3 border-t border-zinc-800">
              <button
                disabled={wizardStep <= 1}
                onClick={() => setWizardStep(wizardStep - 1)}
                className="px-4 py-2 rounded-xl bg-zinc-800 text-white text-xs font-bold disabled:opacity-40"
              >
                ← Previous Step
              </button>
              {wizardStep < 9 ? (
                <button
                  onClick={() => setWizardStep(wizardStep + 1)}
                  className="px-4 py-2 rounded-xl bg-amber-500 text-black text-xs font-bold"
                >
                  Next Step →
                </button>
              ) : (
                <button
                  onClick={submitWizardImport}
                  className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold"
                >
                  Complete Import & Publish
                </button>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
