<script setup lang="ts">
import { computed } from 'vue'
import { estimateCjkUnits, useFiiMeta } from '../composables/useFiiMeta'

const props = defineProps<{
  slideTitle?: string
  subtitle?: string
  takeaway?: string
  panel?: boolean
  fill?: boolean
  bodyClass?: string
  lang?: string
  copyright?: string
  fiiTransition?: string
}>()

const { lang, copyright, transition, slideTitle, pageNum, totalPages } = useFiiMeta(props)

const headerSizeClass = computed(() => {
  const units = estimateCjkUnits(slideTitle.value)
  if (units > 21) return 'hd-sm'
  if (units > 16) return 'hd-md'
  return ''
})
</script>

<template>
  <div
    class="slidev-layout content"
    :class="`fii-lang-${lang}`"
    data-fii-layout="content"
    :data-fii-lang="lang"
    :data-fii-transition="transition"
  >
    <div v-if="slideTitle" class="hd" :class="headerSizeClass">
      <h1>{{ slideTitle }}</h1>
      <p v-if="subtitle" class="sub">{{ subtitle }}</p>
    </div>

    <div
      class="body"
      :class="[
        { panel, fill, 'no-take': !takeaway, 'no-sub': !subtitle },
        bodyClass,
      ]"
    >
      <slot />
    </div>

    <p v-if="takeaway" class="take">{{ takeaway }}</p>

    <div class="foot">
      <span>{{ copyright }}</span>
      <b>{{ pageNum }}/{{ totalPages }}</b>
    </div>
  </div>
</template>
