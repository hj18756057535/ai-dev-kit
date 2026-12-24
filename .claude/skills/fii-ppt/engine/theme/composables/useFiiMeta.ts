import { computed } from 'vue'
import { useSlideContext } from '@slidev/client'

export function normalizeLang(raw?: string): 'zh-CN' | 'zh-TW' | 'en' {
  const s = (raw || 'zh-CN').toLowerCase()
  if (s.includes('tw') || s.includes('hk') || s.includes('hant')) return 'zh-TW'
  if (s.startsWith('en')) return 'en'
  return 'zh-CN'
}

export function estimateCjkUnits(text: string): number {
  let units = 0
  for (const ch of text || '') {
    units += /[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]/.test(ch) ? 1 : 0.58
  }
  return units
}

export function useFiiMeta(props: Record<string, any>) {
  const { $slidev, $nav, $page, $frontmatter } = useSlideContext()

  const lang = computed(() =>
    normalizeLang(props.lang || ($frontmatter as any)?.lang || ($slidev.configs as any)?.lang),
  )

  const copyright = computed(() =>
    props.copyright
    || ($frontmatter as any)?.copyright
    || ($slidev.configs as any)?.copyright
    || '© 2026 FII. Confidential. All rights reserved.',
  )

  const transition = computed(() =>
    props.fiiTransition
    || ($frontmatter as any)?.fiiTransition
    || ($frontmatter as any)?.transition
    || ($slidev.configs as any)?.fiiTransition
    || ($slidev.configs as any)?.transition
    || 'fade',
  )

  const slideTitle = computed(() =>
    props.slideTitle || ($frontmatter as any)?.slideTitle || ($frontmatter as any)?.title || '',
  )

  const pageNum = computed(() => Number($page.value) || 1)
  const totalPages = computed(() => Number($nav.value?.total) || 1)

  return { lang, copyright, transition, slideTitle, pageNum, totalPages }
}
