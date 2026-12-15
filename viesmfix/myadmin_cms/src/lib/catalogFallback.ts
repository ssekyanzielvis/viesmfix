const OVERRIDES_STORAGE_KEY = 'viesmfix_catalog_overrides_v1';
const IA_IMPORTS_STORAGE_KEY = 'viesmfix_ia_imports_v1';
const TMDB_BASE = 'https://api.themoviedb.org/3';
const TMDB_API_KEY =
  (import.meta as any).env?.VITE_TMDB_API_KEY || 'ad99667cab7a86c92a9b8da36a2c36c1';

const GENRE_MAP: Record<number, string> = {
  28: 'Action',
  12: 'Adventure',
  16: 'Animation',
  35: 'Comedy',
  80: 'Crime',
  99: 'Documentary',
  18: 'Drama',
  10751: 'Family',
  14: 'Fantasy',
  36: 'History',
  27: 'Horror',
  10402: 'Music',
  9648: 'Mystery',
  10749: 'Romance',
  878: 'Science Fiction',
  10770: 'TV Movie',
  53: 'Thriller',
  10752: 'War',
  37: 'Western',
  10759: 'Action & Adventure',
  10765: 'Sci-Fi & Fantasy',
};

const CATEGORY_TMDB_QUERIES: Record<
  string,
  { endpoint?: string; params?: Record<string, string | number>; searchQuery?: string }
> = {
  trending: { endpoint: '/trending/movie/week' },
  action: { params: { with_genres: '28' } },
  action_paced: { params: { with_genres: '28,53' } },
  kung_fu: { searchQuery: 'kung fu martial arts' },
  sci_fi: { params: { with_genres: '878' } },
  drama: { params: { with_genres: '18' } },
  thriller: { params: { with_genres: '53' } },
  suspense: { params: { with_genres: '9648,53' } },
  horror: { params: { with_genres: '27' } },
  witches: { searchQuery: 'witch coven magic' },
  halloween: { searchQuery: 'halloween' },
  romance: { params: { with_genres: '10749' } },
  love_story: { params: { with_genres: '10749,18' } },
  fantasy: { params: { with_genres: '14' } },
  crime: { params: { with_genres: '80' } },
  adventure: { params: { with_genres: '12' } },
  family: { params: { with_genres: '10751' } },
  parental_guidance: { params: { with_genres: '10751,12' } },
  adults_18: { params: { with_genres: '53,27,80' } },
  high_school: { searchQuery: 'high school teen' },
  afro: { params: { with_origin_country: 'NG|ZA|KE|GH' } },
  local: { params: { with_origin_country: 'UG|KE|TZ' } },
  nollywood: { params: { with_origin_country: 'NG' } },
  bollywood: { params: { with_origin_country: 'IN' } },
  hollywood: { params: { with_origin_country: 'US' } },
  business: { searchQuery: 'business billionaire corporate' },
  economic: { searchQuery: 'economy finance wall street' },
  political: { searchQuery: 'politics president election' },
  history: { params: { with_genres: '36' } },
  myths: { searchQuery: 'mythology gods legend' },
  biblical_qoranic: { searchQuery: 'bible moses jesus prophet faith' },
  animation: { params: { with_genres: '16' } },
  education: { params: { with_genres: '99' } },
  games: { searchQuery: 'video game gamer virtual' },
  lgbtq: { searchQuery: 'lgbt queer pride' },
  musical: { params: { with_genres: '10402' } },
  war: { params: { with_genres: '10752' } },
  catastrophe: { searchQuery: 'disaster earthquake survival apocalypse' },
  documentary: { params: { with_genres: '99' } },
};

const SEEDED_CATALOG_ITEMS: Record<string, any> = {
  '1423191': {
    id: 1423191,
    title: 'Resident Evil',
    overview:
      'Medical courier Bryan unwittingly finds himself fighting for survival as one fateful, horrifying night collapses around him in chaos.',
    poster_path: '/gAgWJhUSQWCgtKR8170nMkYlBda.jpg',
    backdrop_path: '/8R79AZjX1Bt4219Ub3CrRMsPQsW.jpg',
    release_date: '2026-09-16',
    vote_average: 7.4,
    vote_count: 320,
    popularity: 98.5,
    genres: [
      { id: 27, name: 'Horror' },
      { id: 28, name: 'Action' },
      { id: 878, name: 'Science Fiction' },
    ],
    country: 'US',
    age_rating: '18+',
    stream_url: 'http://localhost:8000/streams/movie_1423191_1794693932_RESIDENT_EVIL.mp4',
    video_availability: 'ready',
    video_filename: 'RESIDENT EVIL.mp4',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '10331': {
    id: 10331,
    title: 'Night of the Living Dead',
    overview:
      'A ragtag group of Pennsylvanians barricade themselves in an old farmhouse to remain safe from a bloodthirsty, flesh-eating breed of monsters.',
    poster_path: 'https://archive.org/services/img/night_of_the_living_dead',
    backdrop_path: 'https://archive.org/services/img/night_of_the_living_dead',
    release_date: '1968-10-04',
    vote_average: 7.6,
    vote_count: 2380,
    popularity: 95.0,
    runtime: 96,
    genres: [
      { id: 27, name: 'Horror' },
      { id: 53, name: 'Thriller' },
    ],
    country: 'US',
    age_rating: '18+',
    ia_identifier: 'night_of_the_living_dead',
    preferred_source: 'internet_archive',
    stream_url:
      'https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead.mp4',
    video_filename: 'night_of_the_living_dead.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '4808': {
    id: 4808,
    title: 'Charade',
    overview:
      'After Regina Lampert falls for the dashing Peter Joshua on a skiing holiday in the French Alps, she discovers upon her return to Paris that her husband has been murdered.',
    poster_path: 'https://archive.org/services/img/Charade1963',
    backdrop_path: 'https://archive.org/services/img/Charade1963',
    release_date: '1963-12-05',
    vote_average: 7.7,
    vote_count: 1410,
    popularity: 92.0,
    runtime: 113,
    genres: [
      { id: 35, name: 'Comedy' },
      { id: 9648, name: 'Mystery' },
      { id: 10749, name: 'Romance' },
      { id: 53, name: 'Thriller' },
    ],
    country: 'US',
    age_rating: 'PG',
    ia_identifier: 'Charade1963',
    preferred_source: 'internet_archive',
    stream_url: 'https://archive.org/download/Charade1963/Charade1963.mp4',
    video_filename: 'Charade1963.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '3085': {
    id: 3085,
    title: 'His Girl Friday',
    overview:
      'Walter Burns is an investigative reporter and former husband of Hildy Johnson, who is about to remarry and leave the newspaper business.',
    poster_path: 'https://archive.org/services/img/his_girl_friday',
    backdrop_path: 'https://archive.org/services/img/his_girl_friday',
    release_date: '1940-01-18',
    vote_average: 7.7,
    vote_count: 980,
    popularity: 88.0,
    runtime: 92,
    genres: [
      { id: 35, name: 'Comedy' },
      { id: 18, name: 'Drama' },
      { id: 10749, name: 'Romance' },
    ],
    country: 'US',
    age_rating: 'PG',
    ia_identifier: 'his_girl_friday',
    preferred_source: 'internet_archive',
    stream_url: 'https://archive.org/download/his_girl_friday/his_girl_friday.mp4',
    video_filename: 'his_girl_friday.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '15856': {
    id: 15856,
    title: 'House on Haunted Hill',
    overview:
      "Eccentric millionaire Frederick Loren invites five strangers to a 'haunted house' party, offering $10,000 to anyone who can survive the night.",
    poster_path: 'https://archive.org/services/img/house_on_haunted_hill_ipod',
    backdrop_path: 'https://archive.org/services/img/house_on_haunted_hill_ipod',
    release_date: '1959-02-17',
    vote_average: 6.8,
    vote_count: 590,
    popularity: 84.0,
    runtime: 75,
    genres: [
      { id: 27, name: 'Horror' },
      { id: 9648, name: 'Mystery' },
    ],
    country: 'US',
    age_rating: '16+',
    ia_identifier: 'house_on_haunted_hill_ipod',
    preferred_source: 'internet_archive',
    stream_url:
      'https://archive.org/download/house_on_haunted_hill_ipod/house_on_haunted_hill.mp4',
    video_filename: 'house_on_haunted_hill.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '26670': {
    id: 26670,
    title: 'The Little Shop of Horrors',
    overview:
      'Seymour Krelborn is a nerdy Skid Row floral assistant who cultivates a bizarre plant that feeds on human blood.',
    poster_path: 'https://archive.org/services/img/TheLittleShopOfHorrors1960',
    backdrop_path: 'https://archive.org/services/img/TheLittleShopOfHorrors1960',
    release_date: '1960-09-14',
    vote_average: 6.3,
    vote_count: 480,
    popularity: 81.0,
    runtime: 72,
    genres: [
      { id: 35, name: 'Comedy' },
      { id: 27, name: 'Horror' },
    ],
    country: 'US',
    age_rating: '16+',
    ia_identifier: 'TheLittleShopOfHorrors1960',
    preferred_source: 'internet_archive',
    stream_url:
      'https://archive.org/download/TheLittleShopOfHorrors1960/TheLittleShopOfHorrors1960.mp4',
    video_filename: 'TheLittleShopOfHorrors1960.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '10513': {
    id: 10513,
    title: 'Plan 9 from Outer Space',
    overview:
      'Extraterrestrials resurrect dead humans as zombies and vampires to stop humanity from creating the Solaranite, a sun-driven bomb.',
    poster_path: 'https://archive.org/services/img/Plan_9_from_Outer_Space_1959',
    backdrop_path: 'https://archive.org/services/img/Plan_9_from_Outer_Space_1959',
    release_date: '1957-07-22',
    vote_average: 4.2,
    vote_count: 620,
    popularity: 79.0,
    runtime: 79,
    genres: [
      { id: 27, name: 'Horror' },
      { id: 878, name: 'Science Fiction' },
    ],
    country: 'US',
    age_rating: 'PG-13',
    ia_identifier: 'Plan_9_from_Outer_Space_1959',
    preferred_source: 'internet_archive',
    stream_url:
      'https://archive.org/download/Plan_9_from_Outer_Space_1959/Plan_9_from_Outer_Space_1959.mp4',
    video_filename: 'Plan_9_from_Outer_Space_1959.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '900101': {
    id: 900101,
    title: 'Who Killed Captain Alex?',
    overview:
      "Uganda's first action-packed blockbuster from Wakaliwood Studios, following Captain Alex's final mission against the Tiger Mafia.",
    poster_path: '',
    release_date: '2010-03-01',
    vote_average: 7.9,
    vote_count: 850,
    popularity: 86.0,
    runtime: 64,
    genres: [
      { id: 28, name: 'Action' },
      { id: 35, name: 'Comedy' },
      { id: 80, name: 'Crime' },
    ],
    country: 'UG',
    age_rating: '16+',
    categories: ['local', 'afro', 'action', 'action_paced', 'trending'],
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
  '900102': {
    id: 900102,
    title: 'Popeye the Sailor Meets Sindbad the Sailor',
    overview:
      'Fleischer Studios two-reel Technicolor animated adventure featuring Popeye, Olive Oyl, and Wimpy.',
    poster_path: 'https://archive.org/services/img/popeye_the_sailor_meets_sindbad_the_sailor',
    release_date: '1936-11-27',
    vote_average: 7.3,
    vote_count: 340,
    popularity: 76.0,
    runtime: 17,
    genres: [
      { id: 16, name: 'Animation' },
      { id: 10751, name: 'Family' },
      { id: 12, name: 'Adventure' },
    ],
    country: 'US',
    age_rating: 'G',
    stream_url:
      'https://archive.org/download/popeye_the_sailor_meets_sindbad_the_sailor/popeye_the_sailor_meets_sindbad_the_sailor_512kb.mp4',
    video_filename: 'popeye_the_sailor_meets_sindbad_the_sailor_512kb.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'movie',
    content_type: 'movie',
  },
};

const SEEDED_TV_SERIES: any[] = [
  {
    id: 800101,
    title: 'Sherlock Holmes (1954 Series)',
    overview:
      'Ronald Howard stars as Sherlock Holmes alongside Howard Marion-Crawford as Dr. Watson in the classic 1954 mystery television series.',
    poster_path: 'https://archive.org/services/img/his_girl_friday',
    release_date: '1954-10-18',
    vote_average: 7.5,
    popularity: 80.0,
    genres: [
      { id: 9648, name: 'Mystery' },
      { id: 18, name: 'Drama' },
      { id: 80, name: 'Crime' },
    ],
    country: 'GB',
    age_rating: 'PG',
    stream_url: 'https://archive.org/download/his_girl_friday/his_girl_friday_512kb.mp4',
    video_availability: 'ready',
    status: 'PUBLISHED',
    media_type: 'tv',
    content_type: 'tv',
  },
  {
    id: 800102,
    title: 'The Beverly Hillbillies (Classic TV)',
    overview:
      'A backwoods mountaineer family strikes oil and moves to Beverly Hills, California.',
    poster_path: '',
    release_date: '1962-09-26',
    vote_average: 7.2,
    popularity: 72.0,
    genres: [
      { id: 35, name: 'Comedy' },
      { id: 10751, name: 'Family' },
    ],
    country: 'US',
    age_rating: 'G',
    status: 'PUBLISHED',
    media_type: 'tv',
    content_type: 'tv',
  },
];

const SEEDED_ACTORS: any[] = [
  {
    id: 5001,
    name: 'Cary Grant',
    overview: 'Legendary Golden Age actor known for Charade, His Girl Friday, and North by Northwest.',
    popularity: 85.0,
    vote_average: 8.5,
  },
  {
    id: 5002,
    name: 'Audrey Hepburn',
    overview: 'Iconic Academy Award-winning actress remembered for Charade, Roman Holiday, and Breakfast at Tiffany’s.',
    popularity: 84.0,
    vote_average: 8.7,
  },
  {
    id: 5003,
    name: 'Vincent Price',
    overview: 'Master of classic horror and suspense cinema including House on Haunted Hill.',
    popularity: 78.0,
    vote_average: 8.1,
  },
];

export function getLocalCatalogOverrides(): Record<string, any> {
  try {
    const raw = localStorage.getItem(OVERRIDES_STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
        return { ...SEEDED_CATALOG_ITEMS, ...parsed };
      }
    }
  } catch {
    // ignore storage errors
  }
  return { ...SEEDED_CATALOG_ITEMS };
}

export function saveLocalCatalogOverride(itemId: string | number, updates: Record<string, any>): any {
  const key = String(itemId);
  const current = getLocalCatalogOverrides();
  const existing = current[key] || {};
  const merged = {
    ...existing,
    ...updates,
    id: /^\d+$/.test(key) ? Number(key) : key,
    updated_at: new Date().toISOString(),
  };
  current[key] = merged;
  try {
    localStorage.setItem(OVERRIDES_STORAGE_KEY, JSON.stringify(current));
  } catch {
    // ignore storage errors
  }
  return merged;
}

export function bulkUpdateLocalCatalog(ids: string[], action: 'publish' | 'archive' | 'delete'): void {
  for (const id of ids) {
    if (action === 'publish') {
      saveLocalCatalogOverride(id, { status: 'PUBLISHED', is_published: true, is_deleted: false });
    } else if (action === 'archive') {
      saveLocalCatalogOverride(id, { status: 'ARCHIVED', is_published: false });
    } else if (action === 'delete') {
      saveLocalCatalogOverride(id, { status: 'ARCHIVED', is_deleted: true });
    }
  }
}

export function inferAgeRating(movie: Record<string, any>): string {
  if (movie.age_rating) return String(movie.age_rating);
  if (movie.extended_metadata?.age_rating) return String(movie.extended_metadata.age_rating);
  if (movie.adult === true) return '18+';

  const genres = Array.isArray(movie.genres) ? movie.genres : [];
  const genreNames = new Set(
    genres.map((g: any) => (typeof g === 'object' ? String(g.name || '') : String(g)).toLowerCase())
  );
  const blob = `${movie.title || ''} ${movie.overview || ''}`.toLowerCase();

  if (genreNames.has('horror') || ['explicit', 'erotic', '18+', 'massacre', 'sadistic'].some((w) => blob.includes(w))) {
    return '18+';
  }
  if (genreNames.has('crime') || genreNames.has('war') || genreNames.has('thriller')) {
    return '16+';
  }
  if (genreNames.has('family') || genreNames.has('animation')) {
    return 'G';
  }
  if (genreNames.has('action') || genreNames.has('science fiction') || genreNames.has('adventure')) {
    return 'PG-13';
  }
  return 'PG';
}

export function inferCountry(movie: Record<string, any>): string {
  if (movie.country) return String(movie.country);
  if (movie.extended_metadata?.country) return String(movie.extended_metadata.country);
  if (Array.isArray(movie.origin_country) && movie.origin_country.length > 0) {
    return String(movie.origin_country[0]);
  }
  const lang = String(movie.original_language || 'en').toLowerCase();
  const map: Record<string, string> = {
    en: 'US',
    hi: 'IN',
    te: 'IN',
    ta: 'IN',
    ko: 'KR',
    ja: 'JP',
    zh: 'CN',
    fr: 'FR',
    es: 'ES',
    sw: 'UG',
    yo: 'NG',
    ig: 'NG',
    ha: 'NG',
    zu: 'ZA',
  };
  return map[lang] || 'US';
}

export function inferCategories(movie: Record<string, any>): string[] {
  const cats: string[] = Array.isArray(movie.categories) ? [...movie.categories] : [];
  const genres = Array.isArray(movie.genres) ? movie.genres : [];
  const genreNames = new Set(
    genres.map((g: any) => (typeof g === 'object' ? String(g.name || '') : String(g)).toLowerCase())
  );
  const blob = `${movie.title || ''} ${movie.overview || ''}`.toLowerCase();
  const country = inferCountry(movie).toUpperCase();
  const age = inferAgeRating(movie);

  if (genreNames.has('action') || genreNames.has('action & adventure')) {
    cats.push('action');
    if (genreNames.has('thriller') || Number(movie.popularity || 0) > 80) cats.push('action_paced');
  }
  if (['kung fu', 'martial art', 'shaolin', 'karate', 'ninja'].some((k) => blob.includes(k))) cats.push('kung_fu');
  if (genreNames.has('science fiction') || genreNames.has('sci-fi') || genreNames.has('sci-fi & fantasy')) {
    cats.push('sci_fi');
  }
  if (genreNames.has('drama')) cats.push('drama');
  if (genreNames.has('thriller')) cats.push('thriller');
  if (genreNames.has('mystery') || genreNames.has('thriller')) cats.push('suspense');
  if (genreNames.has('horror')) cats.push('horror');
  if (['witch', 'coven', 'sorcer', 'spell', 'occult'].some((k) => blob.includes(k))) cats.push('witches');
  if (blob.includes('halloween')) cats.push('halloween');
  if (genreNames.has('romance')) cats.push('romance', 'love_story');
  if (genreNames.has('fantasy') || genreNames.has('sci-fi & fantasy')) cats.push('fantasy');
  if (genreNames.has('crime')) cats.push('crime');
  if (genreNames.has('adventure') || genreNames.has('action & adventure')) cats.push('adventure');
  if (genreNames.has('family')) cats.push('family', 'parental_guidance');
  if (age === 'PG' || age === 'PG-13') cats.push('parental_guidance');
  if (age === '18+') cats.push('adults_18');
  if (['high school', 'teen', 'campus', 'prom', 'college'].some((k) => blob.includes(k))) cats.push('high_school');
  if (['NG', 'GH', 'ZA', 'KE', 'UG', 'TZ'].includes(country)) cats.push('afro');
  if (country === 'UG') cats.push('local');
  if (country === 'NG') cats.push('nollywood');
  if (country === 'IN') cats.push('bollywood');
  if (country === 'US') cats.push('hollywood');
  if (['business', 'corporate', 'startup', 'ceo', 'entrepreneur'].some((k) => blob.includes(k))) cats.push('business');
  if (['bank', 'wall street', 'economy', 'financial', 'stock market'].some((k) => blob.includes(k))) cats.push('economic');
  if (['president', 'senate', 'election', 'political', 'government'].some((k) => blob.includes(k))) cats.push('political');
  if (genreNames.has('history')) cats.push('history');
  if (['myth', 'legend', 'olympus', 'ancient god', 'folklore'].some((k) => blob.includes(k))) cats.push('myths');
  if (['bible', 'biblical', 'jesus', 'moses', 'prophet', 'quran', 'gospel', 'faith'].some((k) => blob.includes(k))) {
    cats.push('biblical_qoranic');
  }
  if (genreNames.has('animation')) cats.push('animation');
  if (genreNames.has('documentary')) cats.push('documentary', 'education');
  if (['video game', 'esports', 'gamer', 'virtual world', 'arcade'].some((k) => blob.includes(k))) cats.push('games');
  if (['lgbt', 'queer', 'gay', 'lesbian', 'pride'].some((k) => blob.includes(k))) cats.push('lgbtq');
  if (genreNames.has('music')) cats.push('musical');
  if (genreNames.has('war')) cats.push('war');
  if (['disaster', 'earthquake', 'tsunami', 'apocalypse', 'meteor', 'catastrophe'].some((k) => blob.includes(k))) {
    cats.push('catastrophe');
  }

  const streamStr = String(movie.stream_url || '');
  if (movie.ia_identifier || streamStr.includes('archive.org/download/')) {
    cats.unshift('internet_archive');
    cats.push('trending');
  }

  const unique = Array.from(new Set(cats.filter(Boolean)));
  return unique.length > 0 ? unique : ['trending'];
}

export function enrichCatalogItem(item: Record<string, any>, override?: Record<string, any>): any {
  const merged: Record<string, any> = { ...item };
  if (override) {
    for (const [k, v] of Object.entries(override)) {
      if ((v !== null && v !== undefined && k !== 'genres') || (k === 'genres' && Array.isArray(v) && v.length > 0)) {
        merged[k] = v;
      }
    }
  }

  merged.age_rating = inferAgeRating(merged);
  merged.country = inferCountry(merged);
  merged.categories = inferCategories(merged);
  merged.media_type = merged.media_type || merged.content_type || 'movie';
  merged.content_type = merged.media_type;

  const streamUrl = merged.stream_url || merged.extended_metadata?.stream_url || '';
  merged.stream_url = streamUrl;
  merged.video_availability =
    streamUrl || merged.video_availability === 'ready' || merged.video_availability === 'available'
      ? 'ready'
      : merged.video_availability || 'metadata_only';

  let status = merged.status || 'PUBLISHED';
  if (status === 'Released' || status === 'Returning Series' || status === 'Ended') {
    status = 'PUBLISHED';
  }
  merged.status = status;
  merged.is_premium = Boolean(merged.is_premium);
  merged.views = Number(merged.views || Math.round(Number(merged.popularity || 0) * 18));
  return merged;
}

function mapTmdbItem(m: any, defaultType: 'movie' | 'tv' = 'movie'): any {
  const genres =
    Array.isArray(m.genres) && m.genres.length > 0
      ? m.genres
      : Array.isArray(m.genre_ids)
      ? m.genre_ids.map((gid: number) => ({ id: gid, name: GENRE_MAP[gid] || 'Movie' }))
      : [];
  const mediaType = m.media_type || ('first_air_date' in m && !('release_date' in m) ? 'tv' : defaultType);
  return enrichCatalogItem({
    id: m.id,
    title: m.title || m.name || '',
    overview: m.overview || '',
    poster_path: m.poster_path || '',
    backdrop_path: m.backdrop_path || '',
    release_date: m.release_date || m.first_air_date || null,
    vote_average: Number(m.vote_average || 0),
    vote_count: Number(m.vote_count || 0),
    popularity: Number(m.popularity || 0),
    genres,
    runtime: m.runtime,
    original_language: m.original_language || 'en',
    origin_country: m.origin_country || [],
    adult: Boolean(m.adult),
    status: m.status || 'PUBLISHED',
    content_type: mediaType,
    media_type: mediaType,
  });
}

async function fetchTmdbJson(endpoint: string, params: Record<string, string | number> = {}): Promise<any[]> {
  if (!TMDB_API_KEY || TMDB_API_KEY === 'mock') return [];
  const url = new URL(`${TMDB_BASE}${endpoint}`);
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (TMDB_API_KEY.startsWith('eyJ') || TMDB_API_KEY.includes('.')) {
    headers.Authorization = `Bearer ${TMDB_API_KEY}`;
  } else {
    url.searchParams.set('api_key', TMDB_API_KEY);
  }
  for (const [k, v] of Object.entries(params)) {
    if (v !== undefined && v !== null && v !== '') {
      url.searchParams.set(k, String(v));
    }
  }
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 6000);
  try {
    const resp = await fetch(url.toString(), { signal: controller.signal, headers });
    if (!resp.ok) return [];
    const data = await resp.json();
    return Array.isArray(data?.results) ? data.results : [];
  } catch {
    return [];
  } finally {
    clearTimeout(timer);
  }
}

function getIaImportOverrides(): any[] {
  try {
    const raw = localStorage.getItem(IA_IMPORTS_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export async function fetchCatalogFallback(opts: {
  activeTab: 'movies' | 'tv' | 'actors';
  search?: string;
  category?: string;
  country?: string;
  ageRating?: string;
  videoStatus?: string;
  page?: number;
}): Promise<any[]> {
  const {
    activeTab,
    search = '',
    category = 'all',
    country = 'all',
    ageRating = 'all',
    videoStatus = 'all',
    page = 1,
  } = opts;

  if (activeTab === 'actors') {
    const rawPeople = search.trim()
      ? await fetchTmdbJson('/search/person', { query: search.trim(), page })
      : await fetchTmdbJson('/person/popular', { page });
    const mappedPeople =
      rawPeople.length > 0
        ? rawPeople.map((p: any) => ({
            id: p.id,
            name: p.name,
            photo_url: p.profile_path || '',
            poster_path: p.profile_path || '',
            popularity: Number(p.popularity || 0),
            vote_average: Number(p.popularity ? Math.min(10, 6 + p.popularity / 50) : 7.5),
            bio: Array.isArray(p.known_for)
              ? `Known for: ${p.known_for.map((k: any) => k.title || k.name).filter(Boolean).join(', ')}`
              : p.known_for_department || 'Actor',
            country: 'US',
            age_rating: 'PG',
          }))
        : SEEDED_ACTORS;
    const qLow = search.trim().toLowerCase();
    return qLow
      ? mappedPeople.filter(
          (a) =>
            (a.name || '').toLowerCase().includes(qLow) ||
            (a.bio || '').toLowerCase().includes(qLow)
        )
      : mappedPeople;
  }

  const overrides = getLocalCatalogOverrides();
  const byId = new Map<string, any>();

  // 1. Seeded & local overrides matching activeTab
  for (const [id, ov] of Object.entries(overrides)) {
    if (ov?.is_deleted) continue;
    const mtype = ov?.media_type || ov?.content_type || 'movie';
    if (activeTab === 'tv' && mtype !== 'tv' && mtype !== 'tv_series') continue;
    if (activeTab === 'movies' && (mtype === 'tv' || mtype === 'tv_series')) continue;
    if (ov?.title) {
      byId.set(String(ov.id || id), enrichCatalogItem(ov, ov));
    }
  }

  if (activeTab === 'tv') {
    for (const s of SEEDED_TV_SERIES) {
      const sid = String(s.id);
      if (!overrides[sid]?.is_deleted && !byId.has(sid)) {
        byId.set(sid, enrichCatalogItem(s, overrides[sid]));
      }
    }
  }

  // Merge any localStorage Internet Archive imports onto matching movie IDs
  if (activeTab === 'movies') {
    for (const iaRec of getIaImportOverrides()) {
      if (!iaRec?.movie_id) continue;
      const mid = String(iaRec.movie_id);
      const existing = byId.get(mid) || {
        id: Number(iaRec.movie_id) || mid,
        title: iaRec.ia_title || iaRec.title || iaRec.ia_identifier,
        overview: iaRec.description || '',
        poster_path: iaRec.thumbnail_url || '',
        release_date: iaRec.ia_year ? `${iaRec.ia_year}-01-01` : undefined,
      };
      byId.set(
        mid,
        enrichCatalogItem(existing, {
          ...overrides[mid],
          stream_url: iaRec.playback_url || existing.stream_url,
          video_filename: iaRec.selected_filename || existing.video_filename,
          video_availability: iaRec.playback_url ? 'ready' : existing.video_availability,
          ia_identifier: iaRec.ia_identifier,
        })
      );
    }
  }

  // 2. Fetch live TMDB catalog directly from browser
  const mediaType = activeTab === 'tv' ? 'tv' : 'movie';
  let tmdbRaw: any[] = [];
  if (search.trim()) {
    const ep = activeTab === 'tv' ? '/search/tv' : '/search/movie';
    const [p1, p2] = await Promise.all([
      fetchTmdbJson(ep, { query: search.trim(), page }),
      fetchTmdbJson(ep, { query: search.trim(), page: page + 1 }),
    ]);
    tmdbRaw = [...p1, ...p2];
  } else {
    const catCfg = CATEGORY_TMDB_QUERIES[category];
    const reqs: Promise<any[]>[] = [];
    if (category !== 'all' && catCfg) {
      if (catCfg.searchQuery) {
        const ep = activeTab === 'tv' ? '/search/tv' : '/search/movie';
        reqs.push(fetchTmdbJson(ep, { query: catCfg.searchQuery, page }));
      } else if (catCfg.endpoint) {
        const ep = activeTab === 'tv' ? '/trending/tv/week' : catCfg.endpoint;
        reqs.push(fetchTmdbJson(ep, { page }));
      } else {
        const ep = activeTab === 'tv' ? '/discover/tv' : '/discover/movie';
        reqs.push(
          fetchTmdbJson(ep, {
            page,
            sort_by: 'popularity.desc',
            ...(catCfg.params || {}),
            ...(country !== 'all' ? { with_origin_country: country } : {}),
          })
        );
      }
    } else if (country !== 'all') {
      const ep = activeTab === 'tv' ? '/discover/tv' : '/discover/movie';
      reqs.push(fetchTmdbJson(ep, { page, with_origin_country: country, sort_by: 'popularity.desc' }));
    } else if (activeTab === 'tv') {
      reqs.push(
        fetchTmdbJson('/trending/tv/week', { page }),
        fetchTmdbJson('/tv/popular', { page }),
        fetchTmdbJson('/tv/top_rated', { page }),
        fetchTmdbJson('/discover/tv', { with_origin_country: 'NG|ZA|KE|UG', page })
      );
    } else {
      reqs.push(
        fetchTmdbJson('/trending/movie/week', { page }),
        fetchTmdbJson('/movie/popular', { page }),
        fetchTmdbJson('/movie/popular', { page: page + 1 }),
        fetchTmdbJson('/movie/top_rated', { page }),
        fetchTmdbJson('/movie/now_playing', { page }),
        fetchTmdbJson('/discover/movie', { with_origin_country: 'NG|ZA|KE|UG', page }),
        fetchTmdbJson('/discover/movie', { with_origin_country: 'IN', page })
      );
    }
    const batches = await Promise.all(reqs);
    tmdbRaw = batches.flat();
  }

  for (const raw of tmdbRaw) {
    if (!raw?.id) continue;
    const mid = String(raw.id);
    if (overrides[mid]?.is_deleted) continue;
    const mapped = mapTmdbItem(raw, mediaType);
    if (byId.has(mid)) {
      byId.set(mid, enrichCatalogItem({ ...mapped, ...byId.get(mid) }, overrides[mid]));
    } else {
      byId.set(mid, enrichCatalogItem(mapped, overrides[mid]));
    }
  }

  let results = Array.from(byId.values());

  // 3. Apply UI filters
  if (search.trim()) {
    const qLow = search.trim().toLowerCase();
    results = results.filter(
      (x) =>
        (x.title || '').toLowerCase().includes(qLow) ||
        (x.overview || '').toLowerCase().includes(qLow)
    );
  }
  if (category && category !== 'all') {
    results = results.filter(
      (x) => category === 'trending' || (Array.isArray(x.categories) && x.categories.includes(category))
    );
  }
  if (country && country !== 'all') {
    const cUp = country.toUpperCase();
    results = results.filter((x) => (x.country || '').toUpperCase() === cUp);
  }
  if (ageRating && ageRating !== 'all') {
    results = results.filter((x) => x.age_rating === ageRating);
  }
  if (videoStatus && videoStatus !== 'all') {
    if (videoStatus === 'ready') {
      results = results.filter((x) => x.video_availability === 'ready' || Boolean(x.stream_url));
    } else if (videoStatus === 'metadata_only') {
      results = results.filter((x) => x.video_availability !== 'ready' && !x.stream_url);
    }
  }

  results.sort((a, b) => {
    const readyA = a.video_availability === 'ready' || a.stream_url ? 1 : 0;
    const readyB = b.video_availability === 'ready' || b.stream_url ? 1 : 0;
    if (readyB !== readyA) return readyB - readyA;
    const ovA = String(a.id) in overrides ? 1 : 0;
    const ovB = String(b.id) in overrides ? 1 : 0;
    if (ovB !== ovA) return ovB - ovA;
    return Number(b.popularity || 0) - Number(a.popularity || 0);
  });

  return results;
}
