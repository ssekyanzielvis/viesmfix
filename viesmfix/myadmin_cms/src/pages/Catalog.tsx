import React, { useState, useEffect, useCallback } from 'react';
import {
    Film, Tv, Users, Plus, Search, Upload, Trash2, Edit2,
    CheckSquare, Square, RefreshCw, Play, Link2, Shield, Globe,
    CheckCircle2, AlertCircle, X, Layers, Sparkles
} from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { api } from '@/lib/api';
import {
    bulkUpdateLocalCatalog,
    fetchCatalogFallback,
    saveLocalCatalogOverride,
} from '@/lib/catalogFallback';
import MovieUploadWizard from '../components/catalog/MovieUploadWizard';

const USER_APP_CATEGORIES = [
    { id: 'all', label: 'All 39 Categories (Full User App Catalog)', group: 'All' },
    { id: 'trending', label: 'Trending Now', group: 'Featured' },
    { id: 'action', label: 'Action', group: 'Action & Thrills' },
    { id: 'action_paced', label: 'Action Paced', group: 'Action & Thrills' },
    { id: 'kung_fu', label: 'Kung Fu & Martial Arts', group: 'Action & Thrills' },
    { id: 'sci_fi', label: 'Science Fiction', group: 'Sci-Fi & Fantasy' },
    { id: 'drama', label: 'Drama', group: 'Drama & Romance' },
    { id: 'thriller', label: 'Thrillers', group: 'Action & Thrills' },
    { id: 'suspense', label: 'Suspense & Mystery', group: 'Action & Thrills' },
    { id: 'horror', label: 'Horrors', group: 'Horror & Supernatural' },
    { id: 'witches', label: 'Witches & Occult', group: 'Horror & Supernatural' },
    { id: 'halloween', label: 'Halloween Specials', group: 'Horror & Supernatural' },
    { id: 'romance', label: 'Romance', group: 'Drama & Romance' },
    { id: 'love_story', label: 'Love Story', group: 'Drama & Romance' },
    { id: 'fantasy', label: 'Fantasy', group: 'Sci-Fi & Fantasy' },
    { id: 'crime', label: 'Crime & Detective', group: 'Action & Thrills' },
    { id: 'adventure', label: 'Adventure', group: 'Action & Thrills' },
    { id: 'family', label: 'Family', group: 'Family & Age Guidance' },
    { id: 'parental_guidance', label: 'Parental Guidance (PG)', group: 'Family & Age Guidance' },
    { id: 'adults_18', label: '18+ Mature Audiences', group: 'Family & Age Guidance' },
    { id: 'high_school', label: 'High School & Teen', group: 'Youth & Lifestyle' },
    { id: 'afro', label: 'Afro Cinema', group: 'Regional & Cultural' },
    { id: 'local', label: 'Local (Ugandan / Wakaliwood)', group: 'Regional & Cultural' },
    { id: 'nollywood', label: 'Nollywood (Nigeria)', group: 'Regional & Cultural' },
    { id: 'bollywood', label: 'Bollywood (India)', group: 'Regional & Cultural' },
    { id: 'hollywood', label: 'Hollywood (USA)', group: 'Regional & Cultural' },
    { id: 'business', label: 'Business & Wall Street', group: 'Society & Knowledge' },
    { id: 'economic', label: 'Economic & Finance', group: 'Society & Knowledge' },
    { id: 'political', label: 'Political', group: 'Society & Knowledge' },
    { id: 'history', label: 'History', group: 'Society & Knowledge' },
    { id: 'myths', label: 'Myths & Legends', group: 'Sci-Fi & Fantasy' },
    { id: 'biblical_qoranic', label: 'Biblical & Quranic', group: 'Faith & Heritage' },
    { id: 'animation', label: 'Animation', group: 'Animation & Gaming' },
    { id: 'education', label: 'Education & Science', group: 'Society & Knowledge' },
    { id: 'games', label: 'Games & Esports', group: 'Animation & Gaming' },
    { id: 'lgbtq', label: 'LGBTQ+', group: 'Drama & Romance' },
    { id: 'musical', label: 'Musical & Dance', group: 'Arts & Music' },
    { id: 'war', label: 'War & Military', group: 'Action & Thrills' },
    { id: 'catastrophe', label: 'Catastrophe & Disaster', group: 'Action & Thrills' },
    { id: 'documentary', label: 'Documentary', group: 'Society & Knowledge' },
];

const COUNTRIES = [
    { code: 'all', label: 'All Countries' },
    { code: 'UG', label: '🇺🇬 Uganda (Local)' },
    { code: 'NG', label: '🇳🇬 Nigeria (Nollywood)' },
    { code: 'US', label: '🇺🇸 USA (Hollywood)' },
    { code: 'IN', label: '🇮🇳 India (Bollywood)' },
    { code: 'KR', label: '🇰🇷 South Korea (K-Drama)' },
    { code: 'ZA', label: '🇿🇦 South Africa' },
    { code: 'KE', label: '🇰🇪 Kenya' },
    { code: 'GH', label: '🇬🇭 Ghana' },
    { code: 'GB', label: '🇬🇧 United Kingdom' },
    { code: 'FR', label: '🇫🇷 France' },
    { code: 'JP', label: '🇯🇵 Japan (Anime)' },
    { code: 'CN', label: '🇨🇳 China / Hong Kong' },
];

const AGE_RATINGS = [
    { id: 'all', label: 'All Age Ratings' },
    { id: 'G', label: 'G — Family Safe' },
    { id: 'PG', label: 'PG — Parental Guidance' },
    { id: 'PG-13', label: 'PG-13 — Teen 13+' },
    { id: '16+', label: '16+ — Mature Teen' },
    { id: '18+', label: '18+ — Adults Only' },
];

const Catalog: React.FC = () => {
    const navigate = useNavigate();
    const [activeTab, setActiveTab] = useState<'movies' | 'tv' | 'actors'>('movies');
    const [items, setItems] = useState<any[]>([]);
    const [loading, setLoading] = useState(true);
    const [loadingMore, setLoadingMore] = useState(false);
    const [search, setSearch] = useState('');
    const [selectedCategory, setSelectedCategory] = useState('all');
    const [selectedCountry, setSelectedCountry] = useState('all');
    const [selectedAgeRating, setSelectedAgeRating] = useState('all');
    const [selectedVideoStatus, setSelectedVideoStatus] = useState('all');
    const [currentPage, setCurrentPage] = useState(1);

    const [selectedIds, setSelectedIds] = useState<string[]>([]);
    const [uploadingId, setUploadingId] = useState<string | null>(null);
    const [uploadProgress, setUploadProgress] = useState<Record<string, number>>({});
    const [uploadBanner, setUploadBanner] = useState<{ type: 'success' | 'error'; message: string } | null>(null);

    const [showModal, setShowModal] = useState(false);
    const [previewItem, setPreviewItem] = useState<any | null>(null);
    const [streamModalItem, setStreamModalItem] = useState<any | null>(null);
    const [customStreamUrl, setCustomStreamUrl] = useState('');
    const [customAgeRating, setCustomAgeRating] = useState('PG-13');
    const [customCountry, setCustomCountry] = useState('US');
    const [customIsPremium, setCustomIsPremium] = useState(false);
    const [customPosterUrl, setCustomPosterUrl] = useState('');
    const [customBackdropUrl, setCustomBackdropUrl] = useState('');
    const [customTrailerUrl, setCustomTrailerUrl] = useState('');
    const [customScheduledAt, setCustomScheduledAt] = useState('');
    const [customIsFeatured, setCustomIsFeatured] = useState(false);
    const [customIsArchived, setCustomIsArchived] = useState(false);
    const [customRightsType, setCustomRightsType] = useState('metadata_only');
    const [customRightsHolder, setCustomRightsHolder] = useState('');
    const [customSubtitles, setCustomSubtitles] = useState<Array<{ language: string; label: string; url: string }>>([]);
    const [customAudioTracks, setCustomAudioTracks] = useState<Array<{ language_code: string; language_label: string; channel_layout: string }>>([
        { language_code: 'en', language_label: 'Original Audio', channel_layout: '2.0' }
    ]);
    const [savingStream, setSavingStream] = useState(false);
    const [uploadingAssetField, setUploadingAssetField] = useState<string | null>(null);

    const handleUploadMediaAsset = async (
        assetType: 'poster' | 'backdrop' | 'subtitle',
        file: File,
        onUploaded: (url: string) => void,
        fieldKey: string
    ) => {
        setUploadingAssetField(fieldKey);
        try {
            const fd = new FormData();
            fd.append('asset_type', assetType);
            fd.append('file', file);
            const res = await api.post('/admin/catalog/media-asset', fd, {
                headers: { 'Content-Type': 'multipart/form-data' },
            });
            if (res.data?.url) {
                onUploaded(res.data.url);
                setUploadBanner({ type: 'success', message: `Uploaded ${assetType} file (${file.name}).` });
            }
        } catch (err: any) {
            setUploadBanner({
                type: 'error',
                message: err?.response?.data?.detail || `Failed to upload ${assetType} file.`,
            });
        } finally {
            setUploadingAssetField(null);
        }
    };

    const [formData, setFormData] = useState<any>({
        id: '', title: '', slug: '', overview: '', poster_path: '', release_date: '',
        runtime: 120, vote_average: 8.0, language: 'en', country: 'US',
        is_featured: false, is_published: true, name: '', bio: '', photo_url: ''
    });

    const fetchCatalog = useCallback(async (pageToLoad = 1, append = false) => {
        if (append) {
            setLoadingMore(true);
        } else {
            setLoading(true);
            setSelectedIds([]);
        }
        try {
            let endpoint = '/catalog/movies';
            if (activeTab === 'tv') endpoint = '/catalog/tv-series';
            if (activeTab === 'actors') endpoint = '/catalog/actors';

            let fetched: any[] = [];
            let backendSucceeded = false;
            try {
                const res = await api.get(endpoint, {
                    params: {
                        search: search || undefined,
                        category: selectedCategory,
                        country: selectedCountry,
                        age_rating: selectedAgeRating,
                        video_status: selectedVideoStatus,
                        page: pageToLoad,
                        pages: 2,
                        limit: 250,
                    },
                    timeout: 8000,
                });
                fetched = Array.isArray(res.data) ? res.data : [];
                backendSucceeded = true;
            } catch {
                backendSucceeded = false;
            }

            const noRestrictiveFilter =
                !search.trim() &&
                selectedCategory === 'all' &&
                selectedCountry === 'all' &&
                selectedAgeRating === 'all' &&
                selectedVideoStatus === 'all';

            if (!backendSucceeded || (fetched.length === 0 && (noRestrictiveFilter || activeTab === 'actors'))) {
                fetched = await fetchCatalogFallback({
                    activeTab,
                    search,
                    category: selectedCategory,
                    country: selectedCountry,
                    ageRating: selectedAgeRating,
                    videoStatus: selectedVideoStatus,
                    page: pageToLoad,
                });
            }

            if (append) {
                setItems(prev => {
                    const existingIds = new Set(prev.map(i => String(i.id)));
                    const uniqueNew = fetched.filter(i => !existingIds.has(String(i.id)));
                    return [...prev, ...uniqueNew];
                });
            } else {
                setItems(fetched);
            }
            setCurrentPage(pageToLoad);
        } catch (err) {
            console.error('Failed to load catalog', err);
            if (!append) setItems([]);
        } finally {
            setLoading(false);
            setLoadingMore(false);
        }
    }, [activeTab, search, selectedCategory, selectedCountry, selectedAgeRating, selectedVideoStatus]);

    useEffect(() => {
        const timer = setTimeout(() => {
            fetchCatalog(1, false);
        }, 250);
        return () => clearTimeout(timer);
    }, [fetchCatalog]);

    const handleLoadMore = () => {
        fetchCatalog(currentPage + 2, true);
    };

    const toggleSelectAll = () => {
        if (selectedIds.length === items.length) {
            setSelectedIds([]);
        } else {
            setSelectedIds(items.map(i => String(i.id)));
        }
    };

    const toggleSelect = (id: string) => {
        const strId = String(id);
        if (selectedIds.includes(strId)) {
            setSelectedIds(selectedIds.filter(i => i !== strId));
        } else {
            setSelectedIds([...selectedIds, strId]);
        }
    };

    const handleBulkAction = async (action: 'publish' | 'archive' | 'delete') => {
        if (!selectedIds.length) return;
        if (action === 'delete' && !window.confirm(`Are you sure you want to archive/delete ${selectedIds.length} items?`)) return;

        try {
            await api.post(`/admin/catalog/bulk/${activeTab}`, {
                ids: selectedIds,
                action
            });
            setUploadBanner({
                type: 'success',
                message: `Successfully applied "${action}" to ${selectedIds.length} catalog items.`
            });
            fetchCatalog(1, false);
        } catch {
            bulkUpdateLocalCatalog(selectedIds, action);
            if (action === 'delete') {
                const delSet = new Set(selectedIds);
                setItems(prev => prev.filter(i => !delSet.has(String(i.id))));
            } else {
                const nextStatus = action === 'publish' ? 'PUBLISHED' : 'ARCHIVED';
                const idSet = new Set(selectedIds);
                setItems(prev => prev.map(i => idSet.has(String(i.id)) ? { ...i, status: nextStatus } : i));
            }
            setSelectedIds([]);
            setUploadBanner({
                type: 'success',
                message: `Applied "${action}" locally to ${selectedIds.length} catalog items.`
            });
        }
    };

    const handleWorkflowChange = async (id: string, action: string) => {
        const statusMap: Record<string, string> = {
            publish_now: 'PUBLISHED',
            submit_for_review: 'PENDING_REVIEW',
            approve: 'APPROVED',
            archive: 'ARCHIVED',
            restore: 'DRAFT',
        };
        const nextStatus = statusMap[action] || 'PUBLISHED';
        try {
            await api.post(`/admin/catalog/${activeTab}/${id}/workflow`, { action });
        } catch {
            saveLocalCatalogOverride(id, { status: nextStatus, is_published: nextStatus === 'PUBLISHED' });
        }
        setItems(prev => prev.map(item =>
            String(item.id) === String(id) ? { ...item, status: nextStatus } : item
        ));
    };

    const handleUpload = async (item: any, file: File) => {
        const movieId = String(item.id);
        setUploadingId(movieId);
        setUploadProgress(prev => ({ ...prev, [movieId]: 1 }));
        setUploadBanner(null);

        try {
            const form = new FormData();
            form.append('file', file);
            form.append('title', item.title || item.name || `Title #${movieId}`);
            form.append('media_type', activeTab === 'tv' ? 'tv' : 'movie');
            if (item.poster_path) form.append('poster_path', item.poster_path);
            if (item.backdrop_path) form.append('backdrop_path', item.backdrop_path);
            if (item.overview) form.append('overview', item.overview);
            if (item.release_date) form.append('release_date', item.release_date);
            if (item.country) form.append('country', item.country);
            if (item.age_rating) form.append('age_rating', item.age_rating);

            const response = await api.post(
                `/admin/catalog/movies/${movieId}/upload-video`,
                form,
                {
                    headers: { 'Content-Type': 'multipart/form-data' },
                    timeout: 0,
                    onUploadProgress: (progressEvent) => {
                        const total = progressEvent.total || file.size || 1;
                        const pct = Math.min(99, Math.round((progressEvent.loaded * 100) / total));
                        setUploadProgress(prev => ({ ...prev, [movieId]: pct }));
                    }
                }
            );

            const streamUrl = response.data?.stream_url;
            setUploadProgress(prev => ({ ...prev, [movieId]: 100 }));

            setItems(prev => prev.map(row =>
                String(row.id) === movieId
                    ? {
                        ...row,
                        stream_url: streamUrl,
                        video_availability: 'ready',
                        video_filename: file.name,
                        status: 'PUBLISHED',
                    }
                    : row
            ));

            setUploadBanner({
                type: 'success',
                message: `Uploaded "${file.name}" for "${item.title || item.name}"! Video is now Ready & Published for users.`
            });
        } catch (err: any) {
            if (!err?.response) {
                const previewUrl = URL.createObjectURL(file);
                saveLocalCatalogOverride(movieId, {
                    title: item.title || item.name,
                    video_availability: 'ready',
                    video_filename: file.name,
                    status: 'PUBLISHED',
                });
                setUploadProgress(prev => ({ ...prev, [movieId]: 100 }));
                setItems(prev => prev.map(row =>
                    String(row.id) === movieId
                        ? {
                            ...row,
                            stream_url: previewUrl,
                            video_availability: 'ready',
                            video_filename: file.name,
                            status: 'PUBLISHED',
                        }
                        : row
                ));
                setUploadBanner({
                    type: 'success',
                    message: `Loaded "${file.name}" for local session preview on "${item.title || item.name}".`
                });
            } else {
                const detail = err?.response?.data?.detail || err?.message || 'Failed to upload video file';
                setUploadBanner({
                    type: 'error',
                    message: `Upload failed for "${item.title || item.name}": ${detail}`
                });
            }
        } finally {
            setUploadingId(null);
        }
    };

    const openStreamConfigModal = (item: any) => {
        setStreamModalItem(item);
        setCustomStreamUrl(item.stream_url || '');
        setCustomAgeRating(item.age_rating || 'PG-13');
        setCustomCountry(item.country || 'US');
        setCustomIsPremium(Boolean(item.is_premium));
        setCustomPosterUrl(item.poster_path || '');
        setCustomBackdropUrl(item.backdrop_path || '');
        setCustomTrailerUrl(item.trailer_url || item.trailer_youtube_key || '');
        setCustomScheduledAt(item.scheduled_release_at ? String(item.scheduled_release_at).slice(0, 16) : '');
        setCustomIsFeatured(Boolean(item.is_featured));
        setCustomIsArchived(Boolean(item.is_archived));
        setCustomRightsType(item.rights_license_type || (item.stream_url ? 'licensed_distribution' : 'metadata_only'));
        setCustomRightsHolder(item.rights_holder || '');
        setCustomSubtitles(Array.isArray(item.subtitles) ? item.subtitles : []);
        setCustomAudioTracks(
            Array.isArray(item.audio_tracks) && item.audio_tracks.length > 0
                ? item.audio_tracks
                : [{ language_code: 'en', language_label: 'Original Audio', channel_layout: '2.0' }]
        );
    };

    const handleSaveStreamConfig = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!streamModalItem) return;
        if (customStreamUrl.trim() && customRightsType === 'metadata_only') {
            setUploadBanner({
                type: 'error',
                message: 'Please attest the video distribution rights (Licensed, Original, or Public Domain) before attaching a playable video stream. TMDB provides metadata only.'
            });
            return;
        }
        setSavingStream(true);
        const movieId = String(streamModalItem.id);
        const trimmedUrl = customStreamUrl.trim();
        const validSubtitles = customSubtitles.filter(s => s.language.trim() && s.url.trim());
        const validAudio = customAudioTracks.filter(a => a.language_code.trim() && a.language_label.trim());
        try {
            const res = await api.post(`/admin/catalog/movies/${movieId}/stream-url`, {
                stream_url: trimmedUrl,
                title: streamModalItem.title || streamModalItem.name,
                media_type: activeTab === 'tv' ? 'tv' : 'movie',
                poster_path: customPosterUrl.trim() || streamModalItem.poster_path,
                backdrop_path: customBackdropUrl.trim() || streamModalItem.backdrop_path,
                overview: streamModalItem.overview,
                country: customCountry,
                age_rating: customAgeRating,
                is_premium: customIsPremium,
                status: customIsArchived ? 'ARCHIVED' : 'PUBLISHED',
            });
            await api.put(`/admin/catalog/movies/${movieId}/control`, {
                title: streamModalItem.title || streamModalItem.name,
                poster_path: customPosterUrl.trim() || streamModalItem.poster_path,
                backdrop_path: customBackdropUrl.trim() || streamModalItem.backdrop_path,
                trailer_url: customTrailerUrl.trim() || undefined,
                stream_url: trimmedUrl,
                subtitles: validSubtitles,
                audio_tracks: validAudio,
                scheduled_release_at: customScheduledAt ? new Date(customScheduledAt).toISOString() : null,
                is_featured: customIsFeatured,
                is_archived: customIsArchived,
                is_published: !customIsArchived,
                is_premium: customIsPremium,
                rights_license_type: customRightsType,
                rights_holder: customRightsHolder.trim() || undefined,
                rights_verified: customRightsType !== 'metadata_only',
            }).catch(() => {});
            const updatedUrl = res.data?.stream_url || trimmedUrl;
            setItems(prev => prev.map(row =>
                String(row.id) === movieId
                    ? {
                        ...row,
                        stream_url: updatedUrl,
                        poster_path: customPosterUrl.trim() || row.poster_path,
                        backdrop_path: customBackdropUrl.trim() || row.backdrop_path,
                        trailer_url: customTrailerUrl.trim(),
                        subtitles: validSubtitles,
                        audio_tracks: validAudio,
                        scheduled_release_at: customScheduledAt || null,
                        is_featured: customIsFeatured,
                        is_archived: customIsArchived,
                        rights_license_type: customRightsType,
                        rights_holder: customRightsHolder.trim(),
                        video_availability: updatedUrl ? 'ready' : 'metadata_only',
                        age_rating: customAgeRating,
                        country: customCountry,
                        is_premium: customIsPremium,
                        status: customIsArchived ? 'ARCHIVED' : 'PUBLISHED',
                    }
                    : row
            ));
            setUploadBanner({
                type: 'success',
                message: `Saved full media, tracks, rights & scheduling controls for "${streamModalItem.title || streamModalItem.name}".`
            });
            setStreamModalItem(null);
        } catch (err: any) {
            if (!err?.response) {
                saveLocalCatalogOverride(movieId, {
                    title: streamModalItem.title || streamModalItem.name,
                    media_type: activeTab === 'tv' ? 'tv' : 'movie',
                    poster_path: streamModalItem.poster_path,
                    backdrop_path: streamModalItem.backdrop_path,
                    overview: streamModalItem.overview,
                    stream_url: trimmedUrl,
                    video_availability: trimmedUrl ? 'ready' : 'metadata_only',
                    age_rating: customAgeRating,
                    country: customCountry,
                    is_premium: customIsPremium,
                    status: 'PUBLISHED',
                });
                setItems(prev => prev.map(row =>
                    String(row.id) === movieId
                        ? {
                            ...row,
                            stream_url: trimmedUrl,
                            video_availability: trimmedUrl ? 'ready' : 'metadata_only',
                            age_rating: customAgeRating,
                            country: customCountry,
                            is_premium: customIsPremium,
                            status: 'PUBLISHED',
                        }
                        : row
                ));
                setUploadBanner({
                    type: 'success',
                    message: `Saved stream settings locally for "${streamModalItem.title || streamModalItem.name}".`
                });
                setStreamModalItem(null);
            } else {
                setUploadBanner({
                    type: 'error',
                    message: err?.response?.data?.detail || 'Failed to save stream settings.'
                });
            }
        } finally {
            setSavingStream(false);
        }
    };

    const handleCreate = async (e: React.FormEvent) => {
        e.preventDefault();
        const endpoint = `/admin/catalog/${activeTab}`;
        const payload = { ...formData, id: formData.id || Math.floor(Math.random() * 900000 + 100000).toString() };
        if (activeTab === 'movies') payload.id = parseInt(payload.id);
        try {
            await api.post(endpoint, payload);
            setShowModal(false);
            fetchCatalog(1, false);
        } catch (err: any) {
            if (!err?.response) {
                saveLocalCatalogOverride(payload.id, {
                    ...payload,
                    media_type: activeTab === 'tv' ? 'tv' : activeTab === 'actors' ? 'actor' : 'movie',
                });
                setShowModal(false);
                setUploadBanner({ type: 'success', message: `Saved "${payload.title || payload.name}" locally.` });
                fetchCatalog(1, false);
            } else {
                setUploadBanner({ type: 'error', message: `Failed to create ${activeTab}` });
            }
        }
    };

    const totalItems = items.length;
    const readyVideosCount = items.filter(i => i.video_availability === 'ready' || Boolean(i.stream_url)).length;
    const publishedCount = items.filter(i => (i.status || 'PUBLISHED') === 'PUBLISHED').length;
    const matureCount = items.filter(i => i.age_rating === '18+' || i.age_rating === '16+').length;

    const getPosterUrl = (path?: string) => {
        if (!path) return '';
        if (path.startsWith('http')) return path;
        return `https://image.tmdb.org/t/p/w200${path}`;
    };

    return (
        <div className="space-y-6 text-zinc-900 dark:text-zinc-100">
            {/* Header & Primary Actions */}
            <div className="flex flex-wrap justify-between items-center gap-4">
                <div>
                    <h1 className="text-2xl font-bold text-zinc-950 dark:text-white flex items-center gap-2.5">
                        <Film className="text-blue-500" /> Unified Content & Catalog Tracker
                    </h1>
                    <p className="text-zinc-500 dark:text-zinc-400 text-sm mt-1">
                        Showing and tracking all Movies & TV Series across all 39 User App categories, countries, and age ratings.
                    </p>
                </div>

                <div className="flex items-center gap-3">
                    <button
                        onClick={() => navigate('/internet-archive')}
                        className="flex items-center gap-2 px-3.5 py-2.5 bg-sky-500/10 border border-sky-500/30 hover:border-sky-500 text-sky-600 dark:text-sky-400 rounded-lg text-sm font-semibold transition-all"
                        title="Open Internet Archive Hybrid Streaming Hub"
                    >
                        <Globe size={16} />
                        Internet Archive Hub
                    </button>
                    <button
                        onClick={() => fetchCatalog(1, false)}
                        className="flex items-center gap-2 px-3.5 py-2.5 bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 hover:border-blue-500 text-zinc-900 dark:text-white rounded-lg text-sm font-medium transition-all"
                        title="Refresh Catalog"
                    >
                        <RefreshCw size={16} className={loading ? 'animate-spin text-blue-500' : ''} />
                        Sync User App Catalog
                    </button>
                    <button
                        onClick={() => navigate('/content/create')}
                        className="flex items-center gap-2 bg-blue-600 hover:bg-blue-700 text-white px-4 py-2.5 rounded-lg font-medium transition-all shadow-lg shadow-blue-600/20"
                    >
                        <Plus size={18} /> Add New {activeTab === 'movies' ? 'Movie' : activeTab === 'tv' ? 'TV Series' : 'Actor'}
                    </button>
                </div>
            </div>

            {/* Real-Time Catalog Tracking Summary Cards */}
            {activeTab !== 'actors' && (
                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
                    <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-4 flex items-center justify-between shadow-sm">
                        <div>
                            <p className="text-xs uppercase tracking-wider text-zinc-500 dark:text-zinc-400 font-semibold">Tracked User App Titles</p>
                            <p className="text-2xl font-bold text-zinc-950 dark:text-white mt-1">{totalItems}</p>
                            <p className="text-xs text-blue-500 mt-0.5">Synced across 39 categories</p>
                        </div>
                        <div className="w-11 h-11 rounded-xl bg-blue-500/15 text-blue-500 flex items-center justify-center">
                            <Layers size={22} />
                        </div>
                    </div>

                    <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-4 flex items-center justify-between shadow-sm">
                        <div>
                            <p className="text-xs uppercase tracking-wider text-zinc-500 dark:text-zinc-400 font-semibold">Videos Uploaded & Ready</p>
                            <p className="text-2xl font-bold text-emerald-500 mt-1">{readyVideosCount}</p>
                            <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-0.5">{totalItems - readyVideosCount} awaiting video upload</p>
                        </div>
                        <div className="w-11 h-11 rounded-xl bg-emerald-500/15 text-emerald-500 flex items-center justify-center">
                            <CheckCircle2 size={22} />
                        </div>
                    </div>

                    <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-4 flex items-center justify-between shadow-sm">
                        <div>
                            <p className="text-xs uppercase tracking-wider text-zinc-500 dark:text-zinc-400 font-semibold">Published in User App</p>
                            <p className="text-2xl font-bold text-zinc-950 dark:text-white mt-1">{publishedCount}</p>
                            <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-0.5">Live on Home & Category rows</p>
                        </div>
                        <div className="w-11 h-11 rounded-xl bg-indigo-500/15 text-indigo-400 flex items-center justify-center">
                            <Globe size={22} />
                        </div>
                    </div>

                    <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-4 flex items-center justify-between shadow-sm">
                        <div>
                            <p className="text-xs uppercase tracking-wider text-zinc-500 dark:text-zinc-400 font-semibold">Age Restricted (16+ / 18+)</p>
                            <p className="text-2xl font-bold text-amber-500 mt-1">{matureCount}</p>
                            <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-0.5">Protected by Parental Gate</p>
                        </div>
                        <div className="w-11 h-11 rounded-xl bg-amber-500/15 text-amber-500 flex items-center justify-center">
                            <Shield size={22} />
                        </div>
                    </div>
                </div>
            )}

            {/* Status / Upload Notification Banner */}
            {uploadBanner && (
                <div className={`flex items-center justify-between p-4 rounded-xl border ${
                    uploadBanner.type === 'success'
                        ? 'bg-emerald-500/10 border-emerald-500/30 text-emerald-500'
                        : 'bg-red-500/10 border-red-500/30 text-red-500'
                }`}>
                    <div className="flex items-center gap-3 text-sm font-medium">
                        {uploadBanner.type === 'success' ? <CheckCircle2 size={18} /> : <AlertCircle size={18} />}
                        <span>{uploadBanner.message}</span>
                    </div>
                    <button onClick={() => setUploadBanner(null)} className="opacity-70 hover:opacity-100">
                        <X size={16} />
                    </button>
                </div>
            )}

            {/* Entity Type Tabs & Multi-Dimensional Filter Bar */}
            <div className="bg-white dark:bg-zinc-900 p-4 rounded-xl border border-zinc-200 dark:border-zinc-800 space-y-4 shadow-sm">
                <div className="flex flex-wrap justify-between items-center gap-4">
                    <div className="flex gap-2">
                        <button
                            onClick={() => setActiveTab('movies')}
                            className={`flex items-center gap-2 px-4 py-2 rounded-lg font-medium transition-all ${activeTab === 'movies' ? 'bg-blue-600 text-white' : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white hover:bg-zinc-100 dark:hover:bg-zinc-800'}`}
                        >
                            <Film size={18} /> Movies
                        </button>
                        <button
                            onClick={() => setActiveTab('tv')}
                            className={`flex items-center gap-2 px-4 py-2 rounded-lg font-medium transition-all ${activeTab === 'tv' ? 'bg-blue-600 text-white' : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white hover:bg-zinc-100 dark:hover:bg-zinc-800'}`}
                        >
                            <Tv size={18} /> TV Series
                        </button>
                        <button
                            onClick={() => setActiveTab('actors')}
                            className={`flex items-center gap-2 px-4 py-2 rounded-lg font-medium transition-all ${activeTab === 'actors' ? 'bg-blue-600 text-white' : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white hover:bg-zinc-100 dark:hover:bg-zinc-800'}`}
                        >
                            <Users size={18} /> Actors & Cast
                        </button>
                    </div>

                    <div className="flex items-center gap-3 flex-1 max-w-md">
                        <div className="relative flex-1">
                            <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" size={18} />
                            <input
                                type="text"
                                placeholder={`Search ${activeTab} by title, keyword, or plot...`}
                                value={search}
                                onChange={(e) => setSearch(e.target.value)}
                                className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg pl-10 pr-4 py-2 text-sm text-zinc-900 dark:text-white focus:outline-none focus:border-blue-500"
                            />
                        </div>
                    </div>
                </div>

                {/* User App Parity Filters: 39 Categories, Country, Age Rating, Video Upload Status */}
                {activeTab !== 'actors' && (
                    <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 pt-3 border-t border-zinc-200 dark:border-zinc-800">
                        <div>
                            <label className="block text-[11px] uppercase tracking-wider text-zinc-500 dark:text-zinc-400 mb-1 font-semibold">
                                User App Category (39 Categories)
                            </label>
                            <select
                                value={selectedCategory}
                                onChange={(e) => setSelectedCategory(e.target.value)}
                                className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg px-3 py-2 text-xs text-zinc-900 dark:text-white focus:outline-none focus:border-blue-500"
                            >
                                {USER_APP_CATEGORIES.map(cat => (
                                    <option key={cat.id} value={cat.id}>
                                        {cat.group !== 'All' ? `[${cat.group}] ${cat.label}` : cat.label}
                                    </option>
                                ))}
                            </select>
                        </div>

                        <div>
                            <label className="block text-[11px] uppercase tracking-wider text-zinc-500 dark:text-zinc-400 mb-1 font-semibold">
                                Country / Origin
                            </label>
                            <select
                                value={selectedCountry}
                                onChange={(e) => setSelectedCountry(e.target.value)}
                                className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg px-3 py-2 text-xs text-zinc-900 dark:text-white focus:outline-none focus:border-blue-500"
                            >
                                {COUNTRIES.map(c => (
                                    <option key={c.code} value={c.code}>{c.label}</option>
                                ))}
                            </select>
                        </div>

                        <div>
                            <label className="block text-[11px] uppercase tracking-wider text-zinc-500 dark:text-zinc-400 mb-1 font-semibold">
                                Parental Guidance / Age Rating
                            </label>
                            <select
                                value={selectedAgeRating}
                                onChange={(e) => setSelectedAgeRating(e.target.value)}
                                className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg px-3 py-2 text-xs text-zinc-900 dark:text-white focus:outline-none focus:border-blue-500"
                            >
                                {AGE_RATINGS.map(r => (
                                    <option key={r.id} value={r.id}>{r.label}</option>
                                ))}
                            </select>
                        </div>

                        <div>
                            <label className="block text-[11px] uppercase tracking-wider text-zinc-500 dark:text-zinc-400 mb-1 font-semibold">
                                Video Stream / Upload Status
                            </label>
                            <select
                                value={selectedVideoStatus}
                                onChange={(e) => setSelectedVideoStatus(e.target.value)}
                                className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg px-3 py-2 text-xs text-zinc-900 dark:text-white focus:outline-none focus:border-blue-500"
                            >
                                <option value="all">All Titles ({totalItems})</option>
                                <option value="ready">✅ Video Uploaded / Ready ({readyVideosCount})</option>
                                <option value="metadata_only">⏳ Needs Video Upload ({totalItems - readyVideosCount})</option>
                            </select>
                        </div>
                    </div>
                )}
            </div>

            {/* Bulk Action Bar */}
            {selectedIds.length > 0 && activeTab !== 'actors' && (
                <div className="bg-blue-500/10 border border-blue-500/30 p-3 rounded-xl flex items-center justify-between animate-fade-in">
                    <span className="text-sm font-medium text-blue-500 ml-2">
                        {selectedIds.length} items selected
                    </span>
                    <div className="flex gap-2">
                        <button
                            onClick={() => handleBulkAction('publish')}
                            className="bg-emerald-500/20 text-emerald-500 hover:bg-emerald-500/30 px-3 py-1.5 rounded-lg text-xs font-semibold transition-all"
                        >
                            Publish Selected
                        </button>
                        <button
                            onClick={() => handleBulkAction('archive')}
                            className="bg-amber-500/20 text-amber-500 hover:bg-amber-500/30 px-3 py-1.5 rounded-lg text-xs font-semibold transition-all"
                        >
                            Archive Selected
                        </button>
                        <button
                            onClick={() => handleBulkAction('delete')}
                            className="bg-red-500/20 text-red-500 hover:bg-red-500/30 px-3 py-1.5 rounded-lg text-xs font-semibold transition-all"
                        >
                            Delete Selected
                        </button>
                    </div>
                </div>
            )}

            {/* Main Data Table */}
            <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl overflow-hidden shadow-xl">
                <div className="overflow-x-auto">
                    <table className="w-full text-left border-collapse">
                        <thead>
                            <tr className="border-b border-zinc-200 dark:border-zinc-800 text-zinc-500 dark:text-zinc-400 text-xs uppercase bg-zinc-50 dark:bg-zinc-950/60">
                                {activeTab !== 'actors' && (
                                    <th className="p-4 w-10">
                                        <button onClick={toggleSelectAll} className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white">
                                            {selectedIds.length === items.length && items.length > 0 ? <CheckSquare size={16} className="text-blue-500" /> : <Square size={16} />}
                                        </button>
                                    </th>
                                )}
                                <th className="p-4 font-semibold">Content & Categories</th>
                                <th className="p-4 font-semibold">Country & Age</th>
                                <th className="p-4 font-semibold">Release / Info</th>
                                {activeTab !== 'actors' && <th className="p-4 font-semibold">Workflow Status</th>}
                                {activeTab !== 'actors' && <th className="p-4 font-semibold">Video Stream & Upload</th>}
                                <th className="p-4 font-semibold text-right">Actions</th>
                            </tr>
                        </thead>
                        <tbody className="divide-y divide-zinc-200 dark:divide-zinc-800 text-sm">
                            {loading ? (
                                <tr>
                                    <td colSpan={7} className="p-12 text-center text-zinc-500 dark:text-zinc-400">
                                        <div className="flex flex-col items-center gap-2">
                                            <RefreshCw size={24} className="animate-spin text-blue-500" />
                                            <span>Loading full User App catalog across all categories...</span>
                                        </div>
                                    </td>
                                </tr>
                            ) : items.length === 0 ? (
                                <tr>
                                    <td colSpan={7} className="p-12 text-center text-zinc-500 dark:text-zinc-400">
                                        No {activeTab} found matching current filters.
                                    </td>
                                </tr>
                            ) : (
                                items.map((item) => {
                                    const itemId = String(item.id);
                                    const isSelected = selectedIds.includes(itemId);
                                    const isUploading = uploadingId === itemId;
                                    const progress = uploadProgress[itemId] || 0;
                                    const isVideoReady = item.video_availability === 'ready' || item.video_availability === 'available' || Boolean(item.stream_url);
                                    const ageRating = item.age_rating || 'PG-13';
                                    const isAdult = ageRating === '18+';

                                    return (
                                        <tr key={itemId} className={`hover:bg-zinc-50 dark:hover:bg-zinc-800/40 transition-colors ${isSelected ? 'bg-blue-500/5' : ''}`}>
                                            {activeTab !== 'actors' && (
                                                <td className="p-4">
                                                    <button onClick={() => toggleSelect(itemId)} className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white">
                                                        {isSelected ? <CheckSquare size={16} className="text-blue-500" /> : <Square size={16} />}
                                                    </button>
                                                </td>
                                            )}

                                            {/* Title, Poster & Category Badges */}
                                            <td className="p-4 max-w-xs">
                                                <div className="flex items-center gap-3">
                                                    <div className="w-11 h-16 rounded-lg bg-zinc-100 dark:bg-zinc-800 overflow-hidden flex-shrink-0 border border-zinc-200 dark:border-zinc-700 relative">
                                                        {(item.poster_path || item.photo_url || item.backdrop_path) ? (
                                                            <img
                                                                src={getPosterUrl(item.poster_path || item.photo_url || item.backdrop_path)}
                                                                alt=""
                                                                className="w-full h-full object-cover"
                                                            />
                                                        ) : (
                                                            <div className="w-full h-full flex items-center justify-center text-zinc-400">
                                                                <Film size={16} />
                                                            </div>
                                                        )}
                                                    </div>
                                                    <div className="min-w-0">
                                                        <p className="font-semibold text-zinc-900 dark:text-white truncate" title={item.title || item.name}>
                                                            {item.title || item.name}
                                                        </p>
                                                        <p className="text-[11px] text-zinc-500 dark:text-zinc-400">
                                                            ID: {item.id} • ⭐ {Number(item.vote_average || 0).toFixed(1)}
                                                        </p>
                                                        {Array.isArray(item.categories) && item.categories.length > 0 && (
                                                            <div className="flex flex-wrap gap-1 mt-1">
                                                                {item.categories.slice(0, 3).map((catId: string) => (
                                                                    <span
                                                                        key={catId}
                                                                        className="px-1.5 py-0.5 rounded bg-zinc-100 dark:bg-zinc-800 text-[10px] text-zinc-600 dark:text-zinc-300 border border-zinc-200 dark:border-zinc-700"
                                                                    >
                                                                        {catId.replace('_', ' ')}
                                                                    </span>
                                                                ))}
                                                            </div>
                                                        )}
                                                    </div>
                                                </div>
                                            </td>

                                            {/* Country & Age Rating */}
                                            <td className="p-4">
                                                <div className="flex flex-col gap-1.5 items-start">
                                                    <span className="px-2 py-0.5 rounded text-xs font-medium bg-zinc-100 dark:bg-zinc-800 text-zinc-800 dark:text-zinc-200 border border-zinc-200 dark:border-zinc-700">
                                                        🌍 {item.country || 'US'}
                                                    </span>
                                                    <span className={`px-2 py-0.5 rounded text-[11px] font-bold ${
                                                        isAdult
                                                            ? 'bg-red-500/20 text-red-500 border border-red-500/40'
                                                            : ageRating === '16+'
                                                            ? 'bg-amber-500/20 text-amber-500 border border-amber-500/30'
                                                            : ageRating === 'G'
                                                            ? 'bg-emerald-500/20 text-emerald-500 border border-emerald-500/30'
                                                            : 'bg-blue-500/20 text-blue-500 border border-blue-500/30'
                                                    }`}>
                                                        {ageRating}
                                                    </span>
                                                </div>
                                            </td>

                                            {/* Release Date & Views */}
                                            <td className="p-4 text-zinc-500 dark:text-zinc-400 text-xs">
                                                <div>{item.release_date || item.birth_date || 'N/A'}</div>
                                                <div className="mt-1 text-[11px] opacity-80">
                                                    {(item.views || 0).toLocaleString()} views
                                                </div>
                                            </td>

                                            {/* Workflow Status */}
                                            {activeTab !== 'actors' && (
                                                <td className="p-4">
                                                    <select
                                                        value={item.status || 'PUBLISHED'}
                                                        onChange={(e) => handleWorkflowChange(itemId, e.target.value)}
                                                        className={`text-xs font-semibold px-2.5 py-1.5 rounded-lg border bg-zinc-50 dark:bg-zinc-950 cursor-pointer focus:outline-none ${
                                                            (item.status || 'PUBLISHED') === 'PUBLISHED' ? 'border-emerald-500/40 text-emerald-500' :
                                                            item.status === 'PENDING_REVIEW' ? 'border-amber-500/40 text-amber-500' :
                                                            item.status === 'ARCHIVED' ? 'border-red-500/40 text-red-500' :
                                                            'border-zinc-300 dark:border-zinc-700 text-zinc-500'
                                                        }`}
                                                    >
                                                        <option value="PUBLISHED" disabled>● Published</option>
                                                        <option value="DRAFT" disabled>● Draft</option>
                                                        <option value="PENDING_REVIEW" disabled>● In Review</option>
                                                        <option value="ARCHIVED" disabled>● Archived</option>
                                                        <optgroup label="Workflow Actions">
                                                            <option value="publish_now">Publish Immediately</option>
                                                            <option value="submit_for_review">Submit for Review</option>
                                                            <option value="approve">Approve</option>
                                                            <option value="archive">Archive</option>
                                                            <option value="restore">Restore to Draft</option>
                                                        </optgroup>
                                                    </select>
                                                </td>
                                            )}

                                            {/* Video Upload & Stream Status */}
                                            {activeTab !== 'actors' && (
                                                <td className="p-4">
                                                    <div className="flex flex-col gap-1.5">
                                                        <div className="flex items-center gap-2">
                                                            {isVideoReady ? (
                                                                <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-semibold bg-emerald-500/15 text-emerald-500 border border-emerald-500/30">
                                                                    <CheckCircle2 size={12} /> Video Ready
                                                                </span>
                                                            ) : (
                                                                <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-medium bg-zinc-100 dark:bg-zinc-800 text-zinc-500 dark:text-zinc-400 border border-zinc-200 dark:border-zinc-700">
                                                                    Metadata Only
                                                                </span>
                                                            )}

                                                            {isVideoReady && item.stream_url && (
                                                                <button
                                                                    onClick={() => setPreviewItem(item)}
                                                                    className="inline-flex items-center gap-1 px-2 py-1 rounded-lg bg-blue-500/15 hover:bg-blue-500/25 text-blue-500 text-xs font-semibold transition-all"
                                                                    title="Preview Uploaded Video"
                                                                >
                                                                    <Play size={12} /> Watch
                                                                </button>
                                                            )}
                                                        </div>

                                                        {isUploading && (
                                                            <div className="w-40">
                                                                <div className="flex justify-between text-[11px] text-blue-500 font-semibold mb-0.5">
                                                                    <span>Uploading video...</span>
                                                                    <span>{progress}%</span>
                                                                </div>
                                                                <div className="w-full h-1.5 bg-zinc-200 dark:bg-zinc-800 rounded-full overflow-hidden">
                                                                    <div
                                                                        className="h-full bg-blue-600 transition-all duration-200"
                                                                        style={{ width: `${progress}%` }}
                                                                    />
                                                                </div>
                                                            </div>
                                                        )}

                                                        {item.video_filename && !isUploading && (
                                                            <span className="text-[11px] text-zinc-500 dark:text-zinc-400 truncate max-w-[180px]" title={item.video_filename}>
                                                                📁 {item.video_filename}
                                                            </span>
                                                        )}
                                                    </div>
                                                </td>
                                            )}

                                            {/* Actions */}
                                            <td className="p-4 text-right">
                                                <div className="flex justify-end items-center gap-1.5">
                                                    {activeTab !== 'actors' && (
                                                        <>
                                                            <label
                                                                className={`cursor-pointer inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg text-xs font-semibold transition-all ${
                                                                    isUploading
                                                                        ? 'bg-blue-500/20 text-blue-500 animate-pulse'
                                                                        : 'bg-blue-600/15 hover:bg-blue-600 text-blue-500 hover:text-white'
                                                                }`}
                                                                title="Upload Video File (MP4, MKV, WebM, MOV)"
                                                            >
                                                                <Upload size={14} />
                                                                <span>{isUploading ? `${progress}%` : isVideoReady ? 'Replace Video' : 'Upload Video'}</span>
                                                                <input
                                                                    type="file"
                                                                    className="hidden"
                                                                    accept="video/*,.mp4,.mkv,.webm,.mov,.m4v"
                                                                    disabled={isUploading}
                                                                    onChange={(e) => {
                                                                        const selected = e.target.files?.[0];
                                                                        if (selected) {
                                                                            handleUpload(item, selected);
                                                                        }
                                                                        e.target.value = '';
                                                                    }}
                                                                />
                                                            </label>

                                                            <button
                                                                onClick={() => openStreamConfigModal(item)}
                                                                className="p-1.5 hover:bg-zinc-100 dark:hover:bg-zinc-800 rounded-lg text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white transition-colors"
                                                                title="Set Stream URL / Age Rating / Country"
                                                            >
                                                                <Link2 size={16} />
                                                            </button>
                                                        </>
                                                    )}

                                                    <button
                                                        onClick={() => navigate(`/content/edit/${item.id}`)}
                                                        className="p-1.5 hover:bg-zinc-100 dark:hover:bg-zinc-800 rounded-lg text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white transition-colors"
                                                        title="Full Metadata Editor"
                                                    >
                                                        <Edit2 size={16} />
                                                    </button>

                                                    <button
                                                        onClick={async () => {
                                                            if (window.confirm(`Archive/Delete "${item.title || item.name}"?`)) {
                                                                try {
                                                                    await api.delete(`/admin/catalog/movies/${item.id}`);
                                                                } catch {
                                                                    saveLocalCatalogOverride(item.id, { is_deleted: true, status: 'ARCHIVED' });
                                                                }
                                                                setItems(prev => prev.filter(r => String(r.id) !== itemId));
                                                            }
                                                        }}
                                                        className="p-1.5 hover:bg-red-500/15 rounded-lg text-zinc-500 dark:text-zinc-400 hover:text-red-500 transition-colors"
                                                        title="Delete / Archive"
                                                    >
                                                        <Trash2 size={16} />
                                                    </button>
                                                </div>
                                            </td>
                                        </tr>
                                    );
                                })
                            )}
                        </tbody>
                    </table>
                </div>

                {/* Pagination / Load More Footer */}
                {activeTab !== 'actors' && !loading && items.length > 0 && (
                    <div className="p-4 border-t border-zinc-200 dark:border-zinc-800 bg-zinc-50 dark:bg-zinc-950/40 flex flex-wrap items-center justify-between gap-4">
                        <div className="text-xs text-zinc-500 dark:text-zinc-400">
                            Showing <span className="text-zinc-900 dark:text-white font-semibold">{items.length}</span> tracked titles from the User App catalog.
                        </div>
                        <button
                            onClick={handleLoadMore}
                            disabled={loadingMore}
                            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-blue-600 hover:bg-blue-700 text-white text-xs font-semibold transition-all disabled:opacity-50"
                        >
                            <Sparkles size={14} className={loadingMore ? 'animate-spin' : ''} />
                            {loadingMore ? 'Loading more titles...' : 'Load More User App Titles (+100)'}
                        </button>
                    </div>
                )}
            </div>

            {/* Video Preview Player Modal */}
            {previewItem && (
                <div className="fixed inset-0 bg-black/85 backdrop-blur-sm flex items-center justify-center z-50 p-4">
                    <div className="bg-zinc-900 border border-zinc-800 rounded-2xl w-full max-w-3xl overflow-hidden shadow-2xl">
                        <div className="p-4 border-b border-zinc-800 flex items-center justify-between">
                            <div>
                                <h3 className="text-white font-bold text-lg flex items-center gap-2">
                                    <Play size={18} className="text-blue-500" /> {previewItem.title || previewItem.name}
                                </h3>
                                <p className="text-xs text-zinc-400 truncate max-w-xl">{previewItem.stream_url}</p>
                            </div>
                            <button
                                onClick={() => setPreviewItem(null)}
                                className="p-1.5 rounded-lg text-zinc-400 hover:text-white hover:bg-white/10"
                            >
                                <X size={20} />
                            </button>
                        </div>
                        <div className="bg-black aspect-video w-full flex items-center justify-center">
                            <video
                                src={previewItem.stream_url}
                                controls
                                autoPlay
                                className="w-full h-full"
                            />
                        </div>
                    </div>
                </div>
            )}

            {/* Quick Stream URL, Age Rating & Country Configuration Modal */}
            {streamModalItem && (
                <div className="fixed inset-0 bg-black/80 backdrop-blur-sm flex items-center justify-center z-50 p-4">
                    <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl w-full max-w-lg overflow-hidden shadow-2xl">
                        <div className="p-5 border-b border-zinc-200 dark:border-zinc-800 flex justify-between items-center">
                            <div>
                                <h2 className="text-lg font-bold text-zinc-900 dark:text-white">Configure Stream & Parental Guidance</h2>
                                <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-0.5">{streamModalItem.title || streamModalItem.name}</p>
                            </div>
                            <button onClick={() => setStreamModalItem(null)} className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white">
                                <X size={20} />
                            </button>
                        </div>
                        <form onSubmit={handleSaveStreamConfig} className="p-5 space-y-4">
                            <div>
                                <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                    Direct Stream URL (.mp4, .m3u8 HLS, or CDN URL)
                                </label>
                                <input
                                    type="text"
                                    placeholder="https://... or http://localhost:8000/streams/..."
                                    value={customStreamUrl}
                                    onChange={(e) => setCustomStreamUrl(e.target.value)}
                                    className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-sm text-zinc-900 dark:text-white focus:border-blue-500 focus:outline-none"
                                />
                            </div>

                            <div className="grid grid-cols-2 gap-4">
                                <div>
                                    <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                        Parental Guidance / Age Rating
                                    </label>
                                    <select
                                        value={customAgeRating}
                                        onChange={(e) => setCustomAgeRating(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-sm text-zinc-900 dark:text-white focus:border-blue-500 focus:outline-none"
                                    >
                                        <option value="G">G (Family Safe)</option>
                                        <option value="PG">PG (Parental Guidance)</option>
                                        <option value="PG-13">PG-13 (Teen 13+)</option>
                                        <option value="16+">16+ (Mature Teen)</option>
                                        <option value="18+">18+ (Adults Only)</option>
                                    </select>
                                </div>

                                <div>
                                    <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                        Origin Country
                                    </label>
                                    <select
                                        value={customCountry}
                                        onChange={(e) => setCustomCountry(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-sm text-zinc-900 dark:text-white focus:border-blue-500 focus:outline-none"
                                    >
                                        {COUNTRIES.filter(c => c.code !== 'all').map(c => (
                                            <option key={c.code} value={c.code}>{c.label}</option>
                                        ))}
                                    </select>
                                </div>
                            </div>

                            {/* Rights Attestation Notice */}
                            <div className="p-3 rounded-xl bg-amber-500/10 border border-amber-500/30 text-xs text-amber-800 dark:text-amber-200">
                                <strong>Content Rights Compliance:</strong> TMDB provides metadata and discovery only. You must independently establish distribution rights before publishing a video file.
                            </div>

                            <div className="grid grid-cols-2 gap-3">
                                <div>
                                    <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                        Distribution Rights Basis
                                    </label>
                                    <select
                                        value={customRightsType}
                                        onChange={(e) => setCustomRightsType(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-sm text-zinc-900 dark:text-white"
                                    >
                                        <option value="metadata_only">Metadata Only (No Video)</option>
                                        <option value="licensed_distribution">Licensed Distribution Rights</option>
                                        <option value="original_production">ViesMFlix Original / Owned</option>
                                        <option value="public_domain">Public Domain / Internet Archive</option>
                                        <option value="creative_commons">Creative Commons (Verified)</option>
                                    </select>
                                </div>
                                <div>
                                    <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                        Rights Holder / Licensor
                                    </label>
                                    <input
                                        type="text"
                                        placeholder="e.g. Studio / Independent Producer"
                                        value={customRightsHolder}
                                        onChange={(e) => setCustomRightsHolder(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-sm text-zinc-900 dark:text-white"
                                    />
                                </div>
                            </div>

                            <div className="grid grid-cols-2 gap-3">
                                <div>
                                    <div className="flex items-center justify-between mb-1">
                                        <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold">
                                            Poster Image
                                        </label>
                                        <label className="text-[11px] font-semibold text-blue-500 hover:underline cursor-pointer">
                                            {uploadingAssetField === 'poster' ? 'Uploading...' : 'Upload File'}
                                            <input
                                                type="file"
                                                accept="image/jpeg,image/png,image/webp"
                                                className="hidden"
                                                onChange={(e) => {
                                                    const f = e.target.files?.[0];
                                                    if (f) handleUploadMediaAsset('poster', f, setCustomPosterUrl, 'poster');
                                                    e.target.value = '';
                                                }}
                                            />
                                        </label>
                                    </div>
                                    <input
                                        type="text"
                                        placeholder="https://... or upload image"
                                        value={customPosterUrl}
                                        onChange={(e) => setCustomPosterUrl(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2 text-xs text-zinc-900 dark:text-white"
                                    />
                                </div>
                                <div>
                                    <div className="flex items-center justify-between mb-1">
                                        <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold">
                                            Backdrop Image
                                        </label>
                                        <label className="text-[11px] font-semibold text-blue-500 hover:underline cursor-pointer">
                                            {uploadingAssetField === 'backdrop' ? 'Uploading...' : 'Upload File'}
                                            <input
                                                type="file"
                                                accept="image/jpeg,image/png,image/webp"
                                                className="hidden"
                                                onChange={(e) => {
                                                    const f = e.target.files?.[0];
                                                    if (f) handleUploadMediaAsset('backdrop', f, setCustomBackdropUrl, 'backdrop');
                                                    e.target.value = '';
                                                }}
                                            />
                                        </label>
                                    </div>
                                    <input
                                        type="text"
                                        placeholder="https://... or upload image"
                                        value={customBackdropUrl}
                                        onChange={(e) => setCustomBackdropUrl(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2 text-xs text-zinc-900 dark:text-white"
                                    />
                                </div>
                            </div>

                            <div className="grid grid-cols-2 gap-3">
                                <div>
                                    <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                        Official Trailer URL / YouTube Key
                                    </label>
                                    <input
                                        type="text"
                                        placeholder="YouTube URL or video ID"
                                        value={customTrailerUrl}
                                        onChange={(e) => setCustomTrailerUrl(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2 text-xs text-zinc-900 dark:text-white"
                                    />
                                </div>
                                <div>
                                    <label className="block text-xs text-zinc-500 dark:text-zinc-400 uppercase tracking-wider font-semibold mb-1">
                                        Schedule Release (Optional)
                                    </label>
                                    <input
                                        type="datetime-local"
                                        value={customScheduledAt}
                                        onChange={(e) => setCustomScheduledAt(e.target.value)}
                                        className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2 text-xs text-zinc-900 dark:text-white"
                                    />
                                </div>
                            </div>

                            {/* Subtitles (.vtt / .srt) Manager */}
                            <div className="p-3 rounded-xl border border-zinc-200 dark:border-zinc-800 space-y-2">
                                <div className="flex items-center justify-between">
                                    <span className="text-xs font-bold uppercase tracking-wider text-zinc-600 dark:text-zinc-300">
                                        Subtitle Tracks (.vtt / .srt)
                                    </span>
                                    <button
                                        type="button"
                                        onClick={() => setCustomSubtitles(prev => [...prev, { language: 'en', label: 'English', url: '' }])}
                                        className="text-xs text-blue-500 hover:underline font-semibold"
                                    >
                                        + Add Subtitle
                                    </button>
                                </div>
                                {customSubtitles.length === 0 && (
                                    <p className="text-xs text-zinc-500">No subtitles attached yet.</p>
                                )}
                                {customSubtitles.map((sub, i) => (
                                    <div key={i} className="grid grid-cols-12 gap-2 items-center">
                                        <input
                                            type="text"
                                            placeholder="en"
                                            value={sub.language}
                                            onChange={e => setCustomSubtitles(prev => prev.map((s, idx) => idx === i ? { ...s, language: e.target.value } : s))}
                                            className="col-span-2 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded p-1.5 text-xs text-zinc-900 dark:text-white"
                                        />
                                        <input
                                            type="text"
                                            placeholder="English"
                                            value={sub.label}
                                            onChange={e => setCustomSubtitles(prev => prev.map((s, idx) => idx === i ? { ...s, label: e.target.value } : s))}
                                            className="col-span-3 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded p-1.5 text-xs text-zinc-900 dark:text-white"
                                        />
                                        <input
                                            type="text"
                                            placeholder="https://.../subtitles.vtt"
                                            value={sub.url}
                                            onChange={e => setCustomSubtitles(prev => prev.map((s, idx) => idx === i ? { ...s, url: e.target.value } : s))}
                                            className="col-span-4 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded p-1.5 text-xs text-zinc-900 dark:text-white"
                                        />
                                        <label className="col-span-2 text-center px-2 py-1.5 rounded bg-blue-600/15 hover:bg-blue-600/25 text-blue-500 text-[11px] font-semibold cursor-pointer">
                                            {uploadingAssetField === `sub-${i}` ? '...' : 'Upload'}
                                            <input
                                                type="file"
                                                accept=".vtt,.srt,text/vtt"
                                                className="hidden"
                                                onChange={(e) => {
                                                    const f = e.target.files?.[0];
                                                    if (f) {
                                                        handleUploadMediaAsset(
                                                            'subtitle',
                                                            f,
                                                            (url) => setCustomSubtitles(prev => prev.map((s, idx) => idx === i ? { ...s, url } : s)),
                                                            `sub-${i}`
                                                        );
                                                    }
                                                    e.target.value = '';
                                                }}
                                            />
                                        </label>
                                        <button
                                            type="button"
                                            onClick={() => setCustomSubtitles(prev => prev.filter((_, idx) => idx !== i))}
                                            className="col-span-1 text-red-500 text-xs font-bold"
                                        >✕</button>
                                    </div>
                                ))}
                            </div>

                            {/* Audio Tracks Manager */}
                            <div className="p-3 rounded-xl border border-zinc-200 dark:border-zinc-800 space-y-2">
                                <div className="flex items-center justify-between">
                                    <span className="text-xs font-bold uppercase tracking-wider text-zinc-600 dark:text-zinc-300">
                                        Audio Tracks
                                    </span>
                                    <button
                                        type="button"
                                        onClick={() => setCustomAudioTracks(prev => [...prev, { language_code: 'lg', language_label: 'Luganda Dub', channel_layout: '2.0' }])}
                                        className="text-xs text-blue-500 hover:underline font-semibold"
                                    >
                                        + Add Audio Track
                                    </button>
                                </div>
                                {customAudioTracks.map((aud, i) => (
                                    <div key={i} className="grid grid-cols-12 gap-2 items-center">
                                        <input
                                            type="text"
                                            placeholder="en"
                                            value={aud.language_code}
                                            onChange={e => setCustomAudioTracks(prev => prev.map((a, idx) => idx === i ? { ...a, language_code: e.target.value } : a))}
                                            className="col-span-2 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded p-1.5 text-xs text-zinc-900 dark:text-white"
                                        />
                                        <input
                                            type="text"
                                            placeholder="Original Audio"
                                            value={aud.language_label}
                                            onChange={e => setCustomAudioTracks(prev => prev.map((a, idx) => idx === i ? { ...a, language_label: e.target.value } : a))}
                                            className="col-span-6 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded p-1.5 text-xs text-zinc-900 dark:text-white"
                                        />
                                        <input
                                            type="text"
                                            placeholder="5.1 / 2.0"
                                            value={aud.channel_layout}
                                            onChange={e => setCustomAudioTracks(prev => prev.map((a, idx) => idx === i ? { ...a, channel_layout: e.target.value } : a))}
                                            className="col-span-3 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded p-1.5 text-xs text-zinc-900 dark:text-white"
                                        />
                                        <button
                                            type="button"
                                            onClick={() => setCustomAudioTracks(prev => prev.filter((_, idx) => idx !== i))}
                                            className="col-span-1 text-red-500 text-xs font-bold"
                                        >✕</button>
                                    </div>
                                ))}
                            </div>

                            <div className="flex flex-wrap gap-4 pt-1">
                                <label className="flex items-center gap-2 text-sm text-zinc-900 dark:text-white cursor-pointer">
                                    <input
                                        type="checkbox"
                                        checked={customIsPremium}
                                        onChange={(e) => setCustomIsPremium(e.target.checked)}
                                        className="rounded border-zinc-300 dark:border-zinc-700 text-blue-600"
                                    />
                                    Premium / VIP Required
                                </label>
                                <label className="flex items-center gap-2 text-sm text-zinc-900 dark:text-white cursor-pointer">
                                    <input
                                        type="checkbox"
                                        checked={customIsFeatured}
                                        onChange={(e) => setCustomIsFeatured(e.target.checked)}
                                        className="rounded border-zinc-300 dark:border-zinc-700 text-purple-600"
                                    />
                                    Feature on Home Hero
                                </label>
                                <label className="flex items-center gap-2 text-sm text-amber-600 dark:text-amber-400 cursor-pointer">
                                    <input
                                        type="checkbox"
                                        checked={customIsArchived}
                                        onChange={(e) => setCustomIsArchived(e.target.checked)}
                                        className="rounded border-zinc-300 dark:border-zinc-700 text-amber-600"
                                    />
                                    Archive (Hide from App)
                                </label>
                            </div>

                            <div className="flex justify-end gap-3 pt-4 border-t border-zinc-200 dark:border-zinc-800">
                                <button
                                    type="button"
                                    onClick={() => setStreamModalItem(null)}
                                    className="px-4 py-2 rounded-lg text-sm font-medium text-zinc-500 hover:bg-zinc-100 dark:hover:bg-zinc-800"
                                >
                                    Cancel
                                </button>
                                <button
                                    type="submit"
                                    disabled={savingStream}
                                    className="px-5 py-2 rounded-lg text-sm font-medium bg-blue-600 hover:bg-blue-700 text-white shadow-lg shadow-blue-600/20"
                                >
                                    {savingStream ? 'Saving...' : 'Save Changes'}
                                </button>
                            </div>
                        </form>
                    </div>
                </div>
            )}

            {/* Creation Modal / Upload Wizard */}
            {showModal && activeTab === 'movies' && (
                <MovieUploadWizard
                    onClose={() => setShowModal(false)}
                    onSuccess={() => {
                        setShowModal(false);
                        fetchCatalog(1, false);
                    }}
                    availableCategories={USER_APP_CATEGORIES.filter(c => c.id !== 'all').map(c => ({ id: c.id, name: c.label }))}
                />
            )}

            {showModal && activeTab !== 'movies' && (
                <div className="fixed inset-0 bg-black/80 backdrop-blur-sm flex items-center justify-center z-50 p-4">
                    <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl w-full max-w-lg overflow-hidden shadow-2xl animate-fade-in">
                        <div className="p-6 border-b border-zinc-200 dark:border-zinc-800 flex justify-between items-center">
                            <h2 className="text-xl font-bold text-zinc-900 dark:text-white capitalize">Add New {activeTab}</h2>
                            <button onClick={() => setShowModal(false)} className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white">✕</button>
                        </div>
                        <form onSubmit={handleCreate} className="p-6 space-y-4 max-h-[75vh] overflow-y-auto">
                            {activeTab === 'actors' ? (
                                <>
                                    <div>
                                        <label className="block text-xs text-zinc-500 uppercase mb-1">Full Name</label>
                                        <input required type="text" value={formData.name} onChange={e => setFormData({ ...formData, name: e.target.value, slug: e.target.value.toLowerCase().replace(/\s+/g, '-') })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                    </div>
                                    <div>
                                        <label className="block text-xs text-zinc-500 uppercase mb-1">Photo URL</label>
                                        <input type="text" value={formData.photo_url} onChange={e => setFormData({ ...formData, photo_url: e.target.value })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                    </div>
                                    <div>
                                        <label className="block text-xs text-zinc-500 uppercase mb-1">Biography</label>
                                        <textarea rows={3} value={formData.bio} onChange={e => setFormData({ ...formData, bio: e.target.value })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                    </div>
                                </>
                            ) : (
                                <>
                                    <div>
                                        <label className="block text-xs text-zinc-500 uppercase mb-1">Title</label>
                                        <input required type="text" value={formData.title} onChange={e => setFormData({ ...formData, title: e.target.value, slug: e.target.value.toLowerCase().replace(/\s+/g, '-') })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                    </div>
                                    <div className="grid grid-cols-2 gap-4">
                                        <div>
                                            <label className="block text-xs text-zinc-500 uppercase mb-1">Release Date</label>
                                            <input type="date" value={formData.release_date} onChange={e => setFormData({ ...formData, release_date: e.target.value })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                        </div>
                                        <div>
                                            <label className="block text-xs text-zinc-500 uppercase mb-1">Country</label>
                                            <input type="text" value={formData.country} onChange={e => setFormData({ ...formData, country: e.target.value })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                        </div>
                                    </div>
                                    <div>
                                        <label className="block text-xs text-zinc-500 uppercase mb-1">Poster URL</label>
                                        <input type="text" value={formData.poster_path} onChange={e => setFormData({ ...formData, poster_path: e.target.value })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                    </div>
                                    <div>
                                        <label className="block text-xs text-zinc-500 uppercase mb-1">Synopsis / Overview</label>
                                        <textarea rows={3} value={formData.overview} onChange={e => setFormData({ ...formData, overview: e.target.value })} className="w-full bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-lg p-2.5 text-zinc-900 dark:text-white text-sm" />
                                    </div>
                                </>
                            )}

                            <div className="flex justify-end gap-3 pt-4 border-t border-zinc-200 dark:border-zinc-800">
                                <button type="button" onClick={() => setShowModal(false)} className="px-4 py-2 rounded-lg text-sm font-medium text-zinc-500 hover:bg-zinc-100 dark:hover:bg-zinc-800">Cancel</button>
                                <button type="submit" className="px-5 py-2 rounded-lg text-sm font-medium bg-blue-600 hover:bg-blue-700 text-white">Save Content</button>
                            </div>
                        </form>
                    </div>
                </div>
            )}
        </div>
    );
};

export default Catalog;
