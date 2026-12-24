<script setup lang="ts">
import { computed } from 'vue'
import { useFiiMeta } from '../composables/useFiiMeta'

const props = defineProps<{
  brand?: string
  coverTitle?: string
  subtitle?: string
  tags?: string
  meta?: string
  lang?: string
  copyright?: string
  fiiTransition?: string
}>()

const { lang, copyright, transition, slideTitle } = useFiiMeta(props)
const rawTitle = computed(() => props.coverTitle || slideTitle.value || '')
const titleLines = computed(() => rawTitle.value.split(/\\n|\n/).filter(Boolean))
</script>

<template>
  <div
    class="slidev-layout cover"
    :class="`fii-lang-${lang}`"
    data-fii-layout="cover"
    :data-fii-lang="lang"
    :data-fii-transition="transition"
  >
    <div class="cv">
      <template v-if="rawTitle || brand">
        <div v-if="brand" class="cv-brand">{{ brand }}</div>
        <h1 v-if="titleLines.length">
          <template v-for="(line, idx) in titleLines" :key="idx">
            <br v-if="idx > 0">{{ line }}
          </template>
        </h1>
        <p v-if="subtitle" class="cv-sub">{{ subtitle }}</p>
        <p v-if="tags" class="cv-tag">{{ tags }}</p>
        <p v-if="meta" class="cv-date">{{ meta }}</p>
      </template>
      <slot />
    </div>
    <div class="foot plain">
      <span>{{ copyright }}</span>
    </div>
  </div>
</template>
