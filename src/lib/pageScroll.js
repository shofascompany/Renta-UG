// Who scrolls the page, and holding it still behind a pop-up.
//
// Phones inside the app (AppShell adds html.app-scroll; main.css): the document itself never scrolls, <body> does.
// When the document scrolls, phone browsers slide their own bars away (fixed bars at the bottom move with them)
// and Android stretches the whole page at the top and bottom edges, floating tab bar included. With <body> as the
// scroller, nothing outside it moves: the tab bar stays exactly where it is.
// Computers and the pages outside the app keep normal page scrolling.
const PHONE = '(max-width: 1023.98px)' // same width as the tab bar (lg:hidden) and main.css

export function innerScroller() {
  if (typeof document === 'undefined' || !document.documentElement.classList.contains('app-scroll')) return null
  return window.matchMedia?.(PHONE).matches ? document.body : null
}
export const pageScroller = () => innerScroller() ?? document.scrollingElement ?? document.documentElement
export const pageScrollY = () => pageScroller().scrollTop
export const scrollPageTo = (options) => pageScroller().scrollTo(options)

// Inside the app on phones: AppShell turns it on while it is shown
export function setAppScroll(on) {
  document.documentElement.classList.toggle('app-scroll', on)
}

// The page behind a pop-up doesn't scroll. Each pop-up takes a hold and gives it back; the page scrolls again once
// every hold is given back (a question on top of a form, a sheet on top of a page…). Returns the "give back".
let holds = 0
export function holdPage() {
  holds++
  document.documentElement.classList.add('page-held')
  let given = false
  return () => {
    if (given) return
    given = true
    holds = Math.max(0, holds - 1)
    if (!holds) document.documentElement.classList.remove('page-held')
  }
}
