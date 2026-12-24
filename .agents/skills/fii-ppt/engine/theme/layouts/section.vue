<script setup lang="ts">
import { useFiiMeta } from '../composables/useFiiMeta'

const props = defineProps<{
  num?: string
  slideTitle?: string
  subtitle?: string
  lang?: string
  copyright?: string
  fiiTransition?: string
}>()

const { lang, copyright, transition, slideTitle } = useFiiMeta(props)
</script>

<template>
  <div
    class="slidev-layout section"
    :class="`fii-lang-${lang}`"
    data-fii-layout="section"
    :data-fii-lang="lang"
    :data-fii-transition="transition"
  >
    <div class="ed">
      <div v-if="num" class="sec-num">{{ num }}</div>
      <h1 v-if="slideTitle">{{ slideTitle }}</h1>
      <i></i>
      <p v-if="subtitle">{{ subtitle }}</p>
      <slot />
    </div>
    <div class="foot plain">
      <span>{{ copyright }}</span>
    </div>
  </div>
</template>
