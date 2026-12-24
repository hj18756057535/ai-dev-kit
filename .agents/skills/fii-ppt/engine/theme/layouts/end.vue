<script setup lang="ts">
import { computed } from 'vue'
import { useFiiMeta } from '../composables/useFiiMeta'

const props = defineProps<{
  slideTitle?: string
  subtitle?: string
  lang?: string
  copyright?: string
  fiiTransition?: string
}>()

const { lang, copyright, transition, slideTitle } = useFiiMeta(props)

const heading = computed(() => {
  if (slideTitle.value) return slideTitle.value
  if (lang.value === 'zh-TW') return '謝謝'
  if (lang.value === 'en') return 'Thank You'
  return '谢谢'
})

const sub = computed(() => {
  if (props.subtitle !== undefined) return props.subtitle
  if (lang.value === 'en') return 'SHARE · COLLABORATE · THRIVE'
  return 'THANK YOU'
})
</script>

<template>
  <div
    class="slidev-layout end"
    :class="`fii-lang-${lang}`"
    data-fii-layout="end"
    :data-fii-lang="lang"
    :data-fii-transition="transition"
  >
    <div class="ed">
      <h1>{{ heading }}</h1>
      <i></i>
      <p v-if="sub">{{ sub }}</p>
      <slot />
    </div>
    <div class="foot plain">
      <span>{{ copyright }}</span>
    </div>
  </div>
</template>
