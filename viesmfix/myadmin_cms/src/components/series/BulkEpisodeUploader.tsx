import React, { useState, useRef } from 'react'
import * as tus from 'tus-js-client'
import { api } from '@/lib/api'
import {
  UploadCloud, FileVideo, AlertTriangle, CheckCircle2, XCircle,
  Pause, Play, RotateCcw, Trash2, ArrowUp, ArrowDown, Loader2, X
} from 'lucide-react'

export interface QueuedEpisodeFile {
  localId: string
  file: File
  filename: string
  sizeBytes: number
  contentType: string
  episodeNumber: number
  title: string
  description: string
  rightsVerified: boolean
  confidence: string
  needsReview: boolean
  validationError?: string
  duplicateWarning?: string
  sessionId?: string
  episodeId?: number
  provider?: string
  uploadUrl?: string
  status: 'queued' | 'initiated' | 'uploading' | 'uploaded' | 'processing' | 'ready' | 'failed' | 'cancelled' | 'paused'
  progress: number
  errorMessage?: string
}

interface Props {
  seriesId: number
  seasonId: number
  seasonNumber: number
  onClose: () => void
  onCompleted: () => void
}

const ALLOWED_EXTS = ['.mp4', '.mov', '.mkv', '.webm', '.m3u8']
const MAX_SIZE_BYTES = 20 * 1024 * 1024 * 1024

function formatBytes(bytes: number): string {
  if (!bytes) return '0 B'
  const k = 1024
  const sizes = ['B', 'KB', 'MB', 'GB']
  const i = Math.min(Math.floor(Math.log(bytes) / Math.log(k)), sizes.length - 1)
  return `${(bytes / Math.pow(k, i)).toFixed(i >= 2 ? 1 : 0)} ${sizes[i]}`
}

export default function BulkEpisodeUploader({ seriesId, seasonId, seasonNumber, onClose, onCompleted }: Props) {
  const [queue, setQueue] = useState<QueuedEpisodeFile[]>([])
  const [jobId, setJobId] = useState<string | null>(null)
  const [overwriteDuplicates, setOverwriteDuplicates] = useState(false)
  const [isDragging, setIsDragging] = useState(false)
  const [isStarting, setIsStarting] = useState(false)
  const [globalError, setGlobalError] = useState<string | null>(null)
  const fileInputRef = useRef<HTMLInputElement>(null)
  const activeUploadsRef = useRef<Record<string, { abort: () => void; tusUpload?: tus.Upload }>>({})

  const handleFilesSelected = async (fileList: FileList | null) => {
    if (!fileList || fileList.length === 0) return
    setGlobalError(null)
    const files = Array.from(fileList)

    let parsedItems: any[] = []
    let conflicts: any[] = []
    try {
      const res = await api.post('/admin/series/parse-filenames', {
        filenames: files.map(f => f.name),
        season_id: seasonId,
      })
      parsedItems = res.data?.items || []
      conflicts = res.data?.conflicts || []
    } catch {
      parsedItems = files.map((f, idx) => ({
        filename: f.name,
        episode_number: idx + 1,
        suggested_title: f.name.replace(/\.[^.]+$/, ''),
        confidence: 'low',
        needs_review: true,
      }))
    }

    const conflictMap = new Map<number, string>()
    conflicts.forEach((c: any) => {
      if (typeof c.index === 'number') conflictMap.set(c.index, c.reason)
    })

    const newItems: QueuedEpisodeFile[] = files.map((file, idx) => {
      const parsed = parsedItems[idx] || {}
      const ext = file.name.includes('.') ? `.${file.name.split('.').pop()?.toLowerCase()}` : ''
      let validationError: string | undefined
      if (!ALLOWED_EXTS.includes(ext)) {
        validationError = `Unsupported format (${ext || 'unknown'}). Allowed: ${ALLOWED_EXTS.join(', ')}`
      } else if (file.size <= 0 || file.size > MAX_SIZE_BYTES) {
        validationError = 'File size must be between 1 byte and 20 GB'
      }

      return {
        localId: `${Date.now()}-${idx}-${Math.random().toString(36).slice(2, 7)}`,
        file,
        filename: file.name,
        sizeBytes: file.size,
        contentType: file.type || 'video/mp4',
        episodeNumber: parsed.episode_number ?? (queue.length + idx + 1),
        title: parsed.suggested_title || `Episode ${queue.length + idx + 1}`,
        description: '',
        rightsVerified: true,
        confidence: parsed.confidence || 'uncertain',
        needsReview: Boolean(parsed.needs_review),
        validationError,
        duplicateWarning: conflictMap.get(idx),
        status: validationError ? 'failed' : 'queued',
        progress: 0,
        errorMessage: validationError,
      }
    })

    setQueue(prev => [...prev, ...newItems])
  }

  const updateItem = (localId: string, patch: Partial<QueuedEpisodeFile>) => {
    setQueue(prev => prev.map(item => (item.localId === localId ? { ...item, ...patch } : item)))
  }

  const moveItem = (index: number, dir: -1 | 1) => {
    setQueue(prev => {
      const next = [...prev]
      const target = index + dir
      if (target < 0 || target >= next.length) return prev
      const [moved] = next.splice(index, 1)
      next.splice(target, 0, moved)
      return next
    })
  }

  const removeItem = (localId: string) => {
    activeUploadsRef.current[localId]?.abort()
    delete activeUploadsRef.current[localId]
    setQueue(prev => prev.filter(item => item.localId !== localId))
  }

  const runDirectUpload = async (item: QueuedEpisodeFile, sessionId: string, uploadUrl: string, provider: string, streamUrl?: string) => {
    updateItem(item.localId, { status: 'uploading', progress: 1, errorMessage: undefined })
    try {
      await api.post(`/admin/series/upload-sessions/${sessionId}/status`, { status: 'uploading' })
    } catch {
      // non-fatal telemetry update
    }

    if (provider === 'cloudflare_stream') {
      return new Promise<void>((resolve) => {
        const upload = new tus.Upload(item.file, {
          endpoint: uploadUrl,
          retryDelays: [0, 1000, 3000, 5000],
          chunkSize: 5 * 1024 * 1024,
          metadata: {
            filename: item.filename,
            filetype: item.contentType,
          },
          onError: async (err) => {
            updateItem(item.localId, { status: 'failed', errorMessage: err.message || 'TUS upload failed' })
            await api.post(`/admin/series/upload-sessions/${sessionId}/status`, {
              status: 'failed',
              error_message: err.message,
            }).catch(() => {})
            resolve()
          },
          onProgress: (bytesUploaded, bytesTotal) => {
            const pct = bytesTotal > 0 ? Math.round((bytesUploaded / bytesTotal) * 100) : 0
            updateItem(item.localId, { progress: pct })
          },
          onSuccess: async () => {
            updateItem(item.localId, { status: 'processing', progress: 100 })
            await api.post(`/admin/series/upload-sessions/${sessionId}/status`, {
              status: 'processing',
            }).catch(() => {})
            // Poll Cloudflare Stream status briefly
            setTimeout(async () => {
              try {
                const poll = await api.get(`/admin/series/upload-sessions/${sessionId}`)
                const st = poll.data?.session?.status || 'processing'
                updateItem(item.localId, { status: st })
              } catch {
                // leave as processing
              }
              onCompleted()
            }, 2500)
            resolve()
          },
        })
        activeUploadsRef.current[item.localId] = {
          abort: () => upload.abort(),
          tusUpload: upload,
        }
        upload.start()
      })
    }

    // Direct XHR PUT to Cloudflare R2 Presigned URL or Local Fallback URL
    return new Promise<void>((resolve) => {
      const xhr = new XMLHttpRequest()
      activeUploadsRef.current[item.localId] = {
        abort: () => {
          xhr.abort()
          updateItem(item.localId, { status: 'cancelled' })
          api.post(`/admin/series/upload-sessions/${sessionId}/status`, { status: 'cancelled' }).catch(() => {})
        },
      }

      xhr.upload.onprogress = (ev) => {
        if (ev.lengthComputable) {
          updateItem(item.localId, { progress: Math.round((ev.loaded / ev.total) * 100) })
        }
      }

      xhr.onload = async () => {
        if (xhr.status >= 200 && xhr.status < 300) {
          if (provider === 'cloudflare_r2') {
            await api.post(`/admin/series/upload-sessions/${sessionId}/status`, {
              status: 'ready',
              stream_url: streamUrl,
            }).catch(() => {})
          }
          updateItem(item.localId, { status: 'ready', progress: 100 })
          onCompleted()
        } else {
          const msg = `Upload failed with HTTP ${xhr.status}`
          updateItem(item.localId, { status: 'failed', errorMessage: msg })
          await api.post(`/admin/series/upload-sessions/${sessionId}/status`, {
            status: 'failed',
            error_message: msg,
          }).catch(() => {})
        }
        resolve()
      }

      xhr.onerror = async () => {
        const msg = 'Network error during direct upload'
        updateItem(item.localId, { status: 'failed', errorMessage: msg })
        await api.post(`/admin/series/upload-sessions/${sessionId}/status`, {
          status: 'failed',
          error_message: msg,
        }).catch(() => {})
        resolve()
      }

      xhr.open('PUT', uploadUrl, true)
      if (provider === 'local') {
        const token = localStorage.getItem('viesmfix_token') || localStorage.getItem('token')
        if (token) xhr.setRequestHeader('Authorization', `Bearer ${token}`)
      }
      xhr.setRequestHeader('Content-Type', item.contentType || 'video/mp4')
      xhr.send(item.file)
    })
  }

  const startBulkUpload = async () => {
    const validItems = queue.filter(q => !q.validationError && q.status === 'queued')
    if (validItems.length === 0) return

    setIsStarting(true)
    setGlobalError(null)

    try {
      const res = await api.post(`/admin/series/${seriesId}/seasons/${seasonId}/bulk-upload/init`, {
        overwrite_duplicates: overwriteDuplicates,
        files: validItems.map((item, idx) => ({
          filename: item.filename,
          content_type: item.contentType,
          size_bytes: item.sizeBytes,
          episode_number: Number(item.episodeNumber),
          title: item.title.trim() || `Episode ${item.episodeNumber}`,
          description: item.description,
          rights_verified: item.rightsVerified,
          sort_order: idx + 1,
        })),
      }, { timeout: 120_000 })

      const createdJobId = res.data?.job?.id
      const sessions = res.data?.sessions || []
      setJobId(createdJobId)

      // Map sessions back to queue items
      const paired = validItems.map((item, idx) => {
        const sess = sessions[idx]
        updateItem(item.localId, {
          sessionId: sess.id,
          episodeId: sess.episode_id,
          provider: sess.provider,
          uploadUrl: sess.upload_url,
          status: 'initiated',
        })
        return { item, sess }
      })

      // Upload with bounded concurrency (3 parallel uploads)
      const concurrency = 3
      let cursor = 0
      const worker = async () => {
        while (cursor < paired.length) {
          const current = paired[cursor++]
          await runDirectUpload(
            current.item,
            current.sess.id,
            current.sess.upload_url,
            current.sess.provider,
            current.sess.stream_url
          )
        }
      }
      await Promise.all(Array.from({ length: Math.min(concurrency, paired.length) }, () => worker()))
    } catch (err: any) {
      const detail = err?.response?.data?.error || err?.response?.data?.detail
      if (detail?.conflicts) {
        setGlobalError(`${detail.message}: ${detail.conflicts.map((c: any) => c.reason).join('; ')}`)
      } else {
        setGlobalError(typeof detail === 'string' ? detail : detail?.message || err?.message || 'Failed to initialize bulk upload')
      }
    } finally {
      setIsStarting(false)
    }
  }

  const retryFailed = async () => {
    if (!jobId) return
    try {
      const res = await api.post(`/admin/series/upload-jobs/${jobId}/retry-failed`)
      const retried = res.data?.retried || []
      for (const sess of retried) {
        const item = queue.find(q => q.sessionId === sess.id)
        if (item) {
          await runDirectUpload(item, sess.id, sess.upload_url, sess.provider, sess.stream_url)
        }
      }
    } catch {
      setGlobalError('Failed to retry failed uploads')
    }
  }

  const togglePause = (item: QueuedEpisodeFile) => {
    const active = activeUploadsRef.current[item.localId]
    if (!active?.tusUpload) return
    if (item.status === 'uploading') {
      active.tusUpload.abort()
      updateItem(item.localId, { status: 'paused' })
    } else if (item.status === 'paused') {
      updateItem(item.localId, { status: 'uploading' })
      active.tusUpload.start()
    }
  }

  const totalCount = queue.length
  const readyCount = queue.filter(q => q.status === 'ready').length
  const failedCount = queue.filter(q => q.status === 'failed').length
  const overallProgress = totalCount > 0
    ? Math.round(queue.reduce((acc, q) => acc + (q.progress || 0), 0) / totalCount)
    : 0

  return (
    <div className="fixed inset-0 z-50 bg-black/70 backdrop-blur-sm flex items-center justify-center p-4">
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-5xl max-h-[90vh] flex flex-col shadow-2xl overflow-hidden">
        {/* Header */}
        <div className="px-6 py-4 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
          <div>
            <h2 className="text-lg font-bold text-zinc-900 dark:text-white">
              Bulk Upload Episodes — Season {seasonNumber}
            </h2>
            <p className="text-xs text-zinc-500 dark:text-zinc-400">
              Drag & drop multiple video files. Episode numbers are auto-detected from filenames (`S01E01`, `Season1_Episode1`, `Episode_01`) and can be edited before upload.
            </p>
          </div>
          <button onClick={onClose} className="p-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800 text-zinc-500">
            <X size={18} />
          </button>
        </div>

        {/* Body */}
        <div className="flex-1 overflow-y-auto p-6 space-y-5">
          {globalError && (
            <div className="p-3 rounded-xl bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-start gap-2">
              <AlertTriangle size={16} className="shrink-0 mt-0.5" />
              <span>{globalError}</span>
            </div>
          )}

          {/* Dropzone */}
          <div
            onDragOver={(e) => { e.preventDefault(); setIsDragging(true) }}
            onDragLeave={() => setIsDragging(false)}
            onDrop={(e) => {
              e.preventDefault()
              setIsDragging(false)
              handleFilesSelected(e.dataTransfer.files)
            }}
            onClick={() => fileInputRef.current?.click()}
            className={`border-2 border-dashed rounded-xl p-8 text-center cursor-pointer transition-colors ${
              isDragging
                ? 'border-blue-500 bg-blue-50/50 dark:bg-blue-950/20'
                : 'border-zinc-300 dark:border-surface-700 hover:border-zinc-400 dark:hover:border-surface-600'
            }`}
          >
            <input
              ref={fileInputRef}
              type="file"
              multiple
              accept="video/mp4,video/webm,video/quicktime,video/x-matroska,.mp4,.mkv,.mov,.webm"
              className="hidden"
              onChange={(e) => handleFilesSelected(e.target.files)}
            />
            <UploadCloud className="mx-auto mb-2 text-zinc-400" size={32} />
            <p className="text-sm font-medium text-zinc-800 dark:text-zinc-200">
              Drop episode video files here or click to browse
            </p>
            <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">
              Supports MP4, MOV, MKV, WEBM up to 20 GB per file. Direct browser-to-Cloudflare upload.
            </p>
          </div>

          {/* Overall Progress */}
          {queue.length > 0 && (
            <div className="p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 space-y-2">
              <div className="flex items-center justify-between text-xs font-medium text-zinc-700 dark:text-zinc-300">
                <span>
                  Queue: {totalCount} files • {readyCount} ready • {failedCount} failed
                </span>
                <span>{overallProgress}%</span>
              </div>
              <div className="h-2 rounded-full bg-zinc-200 dark:bg-surface-800 overflow-hidden">
                <div
                  className="h-full bg-blue-600 transition-all duration-300"
                  style={{ width: `${overallProgress}%` }}
                />
              </div>
              <label className="flex items-center gap-2 text-xs text-zinc-600 dark:text-zinc-400 pt-1">
                <input
                  type="checkbox"
                  checked={overwriteDuplicates}
                  onChange={(e) => setOverwriteDuplicates(e.target.checked)}
                />
                Allow overwriting existing episodes when duplicate episode numbers are intentionally selected
              </label>
            </div>
          )}

          {/* Queue Table */}
          {queue.length > 0 && (
            <div className="space-y-2">
              {queue.map((item, idx) => (
                <div
                  key={item.localId}
                  className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 bg-white dark:bg-surface-950/60 space-y-2"
                >
                  <div className="flex flex-wrap items-center gap-3">
                    <div className="flex items-center gap-1">
                      <button
                        type="button"
                        disabled={idx === 0 || item.status !== 'queued'}
                        onClick={() => moveItem(idx, -1)}
                        className="p-1 text-zinc-400 hover:text-zinc-700 disabled:opacity-30"
                        title="Move up"
                      >
                        <ArrowUp size={14} />
                      </button>
                      <button
                        type="button"
                        disabled={idx === queue.length - 1 || item.status !== 'queued'}
                        onClick={() => moveItem(idx, 1)}
                        className="p-1 text-zinc-400 hover:text-zinc-700 disabled:opacity-30"
                        title="Move down"
                      >
                        <ArrowDown size={14} />
                      </button>
                    </div>

                    <FileVideo size={18} className="text-blue-500 shrink-0" />

                    <div className="w-20">
                      <label className="block text-[10px] uppercase text-zinc-400">Ep #</label>
                      <input
                        type="number"
                        min={1}
                        disabled={item.status !== 'queued'}
                        value={item.episodeNumber}
                        onChange={(e) => updateItem(item.localId, { episodeNumber: Number(e.target.value) || 1 })}
                        className="w-full px-2 py-1 text-xs rounded border border-zinc-300 dark:border-surface-700 bg-transparent text-zinc-900 dark:text-white"
                      />
                    </div>

                    <div className="flex-1 min-w-[180px]">
                      <label className="block text-[10px] uppercase text-zinc-400">Episode Title</label>
                      <input
                        type="text"
                        disabled={item.status !== 'queued'}
                        value={item.title}
                        onChange={(e) => updateItem(item.localId, { title: e.target.value })}
                        className="w-full px-2 py-1 text-xs rounded border border-zinc-300 dark:border-surface-700 bg-transparent text-zinc-900 dark:text-white"
                      />
                    </div>

                    <div className="text-right text-xs text-zinc-500 w-24">
                      <div>{formatBytes(item.sizeBytes)}</div>
                      <div className="text-[10px] truncate">{item.filename}</div>
                    </div>

                    <div className="flex items-center gap-1.5">
                      {item.status === 'ready' && <CheckCircle2 size={16} className="text-emerald-500" />}
                      {item.status === 'failed' && <XCircle size={16} className="text-red-500" />}
                      {(item.status === 'uploading' || item.status === 'processing') && (
                        <Loader2 size={16} className="animate-spin text-blue-500" />
                      )}
                      <span className="text-xs font-medium capitalize text-zinc-700 dark:text-zinc-300 w-20">
                        {item.status}
                      </span>

                      {item.provider === 'cloudflare_stream' && (item.status === 'uploading' || item.status === 'paused') && (
                        <button
                          type="button"
                          onClick={() => togglePause(item)}
                          className="p-1.5 rounded hover:bg-zinc-100 dark:hover:bg-surface-800 text-zinc-600 dark:text-zinc-300"
                          title={item.status === 'uploading' ? 'Pause' : 'Resume'}
                        >
                          {item.status === 'uploading' ? <Pause size={14} /> : <Play size={14} />}
                        </button>
                      )}

                      <button
                        type="button"
                        onClick={() => removeItem(item.localId)}
                        className="p-1.5 rounded hover:bg-red-50 dark:hover:bg-red-950/40 text-red-500"
                        title="Cancel / Remove"
                      >
                        <Trash2 size={14} />
                      </button>
                    </div>
                  </div>

                  {(item.needsReview || item.duplicateWarning || item.errorMessage) && (
                    <div className="flex flex-wrap gap-2 text-xs">
                      {item.needsReview && (
                        <span className="px-2 py-0.5 rounded bg-amber-100 dark:bg-amber-950/50 text-amber-700 dark:text-amber-300">
                          Review detected number ({item.confidence})
                        </span>
                      )}
                      {item.duplicateWarning && (
                        <span className="px-2 py-0.5 rounded bg-amber-100 dark:bg-amber-950/50 text-amber-700 dark:text-amber-300">
                          {item.duplicateWarning}
                        </span>
                      )}
                      {item.errorMessage && (
                        <span className="px-2 py-0.5 rounded bg-red-100 dark:bg-red-950/50 text-red-700 dark:text-red-300">
                          {item.errorMessage}
                        </span>
                      )}
                    </div>
                  )}

                  {item.progress > 0 && (
                    <div className="h-1.5 rounded-full bg-zinc-200 dark:bg-surface-800 overflow-hidden">
                      <div
                        className={`h-full transition-all ${item.status === 'failed' ? 'bg-red-500' : item.status === 'ready' ? 'bg-emerald-500' : 'bg-blue-600'}`}
                        style={{ width: `${item.progress}%` }}
                      />
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>

        {/* Footer */}
        <div className="px-6 py-4 border-t border-zinc-200 dark:border-surface-800 flex items-center justify-between">
          <div className="flex items-center gap-2">
            {failedCount > 0 && jobId && (
              <button
                type="button"
                onClick={retryFailed}
                className="px-3 py-2 rounded-xl border border-amber-300 dark:border-amber-800 text-amber-700 dark:text-amber-300 text-xs font-semibold flex items-center gap-1.5 hover:bg-amber-50 dark:hover:bg-amber-950/30"
              >
                <RotateCcw size={14} /> Retry Failed ({failedCount})
              </button>
            )}
          </div>
          <div className="flex items-center gap-3">
            <button
              type="button"
              onClick={onClose}
              className="px-4 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 text-sm font-medium text-zinc-700 dark:text-zinc-300"
            >
              Close
            </button>
            <button
              type="button"
              disabled={isStarting || queue.filter(q => !q.validationError && q.status === 'queued').length === 0}
              onClick={startBulkUpload}
              className="px-5 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 disabled:opacity-50 text-white text-sm font-semibold flex items-center gap-2"
            >
              {isStarting ? <Loader2 size={15} className="animate-spin" /> : <UploadCloud size={15} />}
              Start Bulk Upload
            </button>
          </div>
        </div>
      </div>
    </div>
  )
}
