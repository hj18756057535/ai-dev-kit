<script setup lang="ts">
import { computed } from 'vue'

defineOptions({ inheritAttrs: false })

const props = withDefaults(defineProps<{
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
  tag?: string
}>(), {
  anim: 'fade',
  tag: 'div',
})

const hasStep = computed(() => props.step !== undefined && props.step !== '' && Number(props.step) > 0)
const stepNum = computed(() => (hasStep.value ? Number(props.step) : undefined))
</script>

<template>
  <v-click v-if="hasStep" :at="stepNum">
    <component
      :is="tag"
      class="fii-step"
      :data-step="stepNum"
      :data-anim="anim"
      :data-morph="morph || undefined"
      v-bind="$attrs"
    >
      <slot />
    </component>
  </v-click>
  <component
    :is="tag"
    v-else
    :data-morph="morph || undefined"
    v-bind="$attrs"
  >
    <slot />
  </component>
</template>
