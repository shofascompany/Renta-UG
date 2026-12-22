// Saves a file to the phone or computer (its Downloads). An iPhone app added to the home screen can't download files:
// there the share sheet opens instead ("Save to Files"), when it can.
const standaloneIOS = () => /iP(hone|ad|od)/.test(navigator.userAgent) && Boolean(window.matchMedia?.('(display-mode: standalone)').matches)

export async function saveFile(blob, name) {
  if (standaloneIOS()) {
    const file = new File([blob], name, { type: blob.type || 'application/octet-stream' })
    if (navigator.canShare?.({ files: [file] })) {
      try {
        await navigator.share({ files: [file], title: name })
        return
      } catch (e) {
        if (e?.name === 'AbortError') return // closed by the person: nothing more to do
      }
    }
  }
  const url = URL.createObjectURL(blob)
  const a = Object.assign(document.createElement('a'), { href: url, download: name, rel: 'noopener' })
  document.body.append(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 10_000)
}
