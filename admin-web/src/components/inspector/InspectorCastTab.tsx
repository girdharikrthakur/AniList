import { IconDatabase, IconUsers } from '../MinimalistIcons';
import { resolveMediaUrl } from '@/lib/api';
import type { AnimeDetail } from '@/types/admin';

interface InspectorCastTabProps {
  detail: AnimeDetail;
  onCatchEverything: () => void;
  isCatchingEverything: boolean;
}

export function InspectorCastTab({
  detail,
  onCatchEverything,
  isCatchingEverything,
}: InspectorCastTabProps) {
  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
          Characters &amp; Voice Actors ({detail.characters?.length ?? 0})
        </h4>
        <span className="text-[11px] text-slate-400">
          Archived local profiles &amp; actor credits
        </span>
      </div>

      {!detail.characters || detail.characters.length === 0 ? (
        <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-8 text-center space-y-3">
          <IconUsers className="mx-auto h-8 w-8 text-slate-400 mb-2" />
          <p className="text-xs text-slate-400">
            No characters or voice actors cached in local DB yet.
          </p>
          <button
            type="button"
            onClick={onCatchEverything}
            disabled={isCatchingEverything}
            className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-3 py-1.5 text-xs font-semibold shadow-sm transition-all cursor-pointer"
          >
            <IconDatabase className="h-3.5 w-3.5" />
            Catch Everything Now
          </button>
        </div>
      ) : (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          {detail.characters.map((char) => (
            <div
              key={char.id}
              className="flex items-center justify-between rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-3 gap-3"
            >
              <div className="flex items-center gap-3 min-w-0">
                <div className="h-12 w-12 shrink-0 overflow-hidden rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-200 dark:bg-slate-800">
                  {char.image_url ? (
                    <img
                      src={resolveMediaUrl(char.image_url)}
                      alt={char.name}
                      className="h-full w-full object-cover"
                      onError={(e) => {
                        (e.target as HTMLImageElement).style.display = 'none';
                      }}
                    />
                  ) : (
                    <div className="flex h-full items-center justify-center text-slate-400">
                      <IconUsers className="h-4 w-4" />
                    </div>
                  )}
                </div>
                <div className="min-w-0">
                  <p className="truncate text-xs font-semibold text-slate-800 dark:text-slate-100">
                    {char.name}
                  </p>
                  <span className="rounded bg-slate-200/80 dark:bg-slate-800 px-1.5 py-0.5 text-[10px] font-medium text-slate-600 dark:text-slate-300">
                    {char.role || 'CHARACTER'}
                  </span>
                </div>
              </div>

              <div className="flex flex-col items-end gap-1 shrink-0 text-right">
                {(char.voice_actors || []).slice(0, 2).map((va) => (
                  <div key={va.id} className="flex items-center gap-1.5">
                    <div className="text-[11px]">
                      <p className="truncate font-medium text-slate-700 dark:text-slate-300 max-w-[100px]">{va.name}</p>
                      <span className="text-[10px] text-slate-400">{va.language || 'VA'}</span>
                    </div>
                    {va.image_url && (
                      <img
                        src={resolveMediaUrl(va.image_url)}
                        alt={va.name}
                        className="h-7 w-7 rounded-full object-cover border border-slate-300 dark:border-slate-700"
                        onError={(e) => {
                          (e.target as HTMLImageElement).style.display = 'none';
                        }}
                      />
                    )}
                  </div>
                ))}
              </div>
            </div>
          ))}
        </div>
      )}

      {detail.staff && detail.staff.length > 0 && (
        <div className="space-y-3 pt-4 border-t border-slate-200 dark:border-slate-800">
          <div className="flex items-center justify-between">
            <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
              Key Production Crew &amp; Staff ({detail.staff.length})
            </h4>
            <span className="text-[11px] text-slate-400">
              Directors, Authors, Composers &amp; Designers
            </span>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            {detail.staff.map((s, idx) => (
              <div
                key={idx}
                className="flex items-center justify-between rounded-lg border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-2.5 text-xs"
              >
                <div className="flex items-center gap-2.5 min-w-0">
                  {s.image ? (
                    <img
                      src={resolveMediaUrl(s.image)}
                      alt={s.name}
                      className="h-9 w-9 rounded-full object-cover shrink-0 border border-slate-200 dark:border-slate-700"
                      onError={(e) => {
                        (e.target as HTMLImageElement).style.display = 'none';
                      }}
                    />
                  ) : (
                    <div className="flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 dark:bg-slate-800 text-slate-400 shrink-0">
                      <IconUsers className="h-4 w-4" />
                    </div>
                  )}
                  <div className="min-w-0">
                    <p className="truncate font-semibold text-slate-900 dark:text-slate-100">{s.name}</p>
                    <span className="text-[10px] font-medium text-amber-600 dark:text-amber-400">{s.role}</span>
                  </div>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
