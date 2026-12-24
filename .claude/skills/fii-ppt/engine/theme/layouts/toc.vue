<script setup lang="ts">
import { computed } from 'vue'
import { useFiiMeta } from '../composables/useFiiMeta'

interface TocItem {
  num?: string
  title: string
  desc?: string
}

const props = defineProps<{
  slideTitle?: string
  items?: (string | TocItem)[]
  lang?: string
  copyright?: string
  fiiTransition?: string
}>()

const { lang, copyright, transition, slideTitle } = useFiiMeta(props)

const heading = computed(() => {
  if (slideTitle.value) return slideTitle.value
  if (lang.value === 'zh-TW') return '目錄'
  if (lang.value === 'en') return 'Contents'
  return '目录'
})

const normalizedItems = computed<TocItem[]>(() =>
  (props.items || []).map((it, idx) =>
    typeof it === 'string'
      ? { num: String(idx + 1).padStart(2, '0'), title: it }
      : { num: it.num || String(idx + 1).padStart(2, '0'), title: it.title, desc: it.desc },
  ),
)
</script>

<template>
  <div
    class="slidev-layout toc"
    :class="`fii-lang-${lang}`"
    data-fii-layout="toc"
    :data-fii-lang="lang"
    :data-fii-transition="transition"
  >
    <h1 class="toc-title">{{ heading }}</h1>
    <div v-if="normalizedItems.length" class="toc-list">
      <div v-for="(item, idx) in normalizedItems" :key="idx" class="toc-item">
        <span class="toc-num">{{ item.num }}</span>
        <span class="toc-label">{{ item.title }}</span>
        <span v-if="item.desc" class="toc-desc">{{ item.desc }}</span>
      </div>
    </div>
    <slot />
    <div class="foot">
      <span>{{ copyright }}</span>
    </div>
  </div>
</template>
