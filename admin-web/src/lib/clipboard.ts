/**
 * Copy text to clipboard gracefully with browser fallback and caller toast hooks.
 */
export async function copyTextToClipboard(
  text: string,
  options?: {
    onSuccess?: () => void;
    onError?: (err: unknown) => void;
  }
): Promise<boolean> {
  try {
    if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text);
      options?.onSuccess?.();
      return true;
    }
    throw new Error('Clipboard API unavailable');
  } catch (err) {
    options?.onError?.(err);
    return false;
  }
}
