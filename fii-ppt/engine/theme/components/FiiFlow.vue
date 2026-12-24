<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface FlowStepItem {
  num?: string | number
  title: string
  desc?: string
  tag?: string
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}

withDefaults(defineProps<{
  heading?: string
  sub?: string
  color?: 'blue' | 'teal' | 'purple' | 'navy'
  compact?: boolean
  steps: FlowStepItem[]
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
}>(), {
  color: 'teal',
  compact: false,
  anim: 'fade',
})

function splitLines(s?: string) {
  return (s || '').split(/\\n|\n/).filter(Boolean)
}
</script>

<template>
  <div v-if="heading || sub" class="fii-flow-head" :class="[`c-${color}`, { compact }]">
    <b v-if="heading">{{ heading }}</b>
    <span v-if="sub">{{ sub }}</span>
  </div>
  <FiiStep
    class="fii-flow"
    :class="[`c-${color}`, { compact }]"
    :style="{ '--flow-cols': steps.length }"
    :step="step"
    :anim="anim"
  >
    <FiiStep
      v-for="(item, idx) in steps"
      :key="idx"
      tag="section"
      class="fii-flow-step"
      :step="item.step"
      :anim="item.anim || 'wipe'"
      :morph="item.morph"
    >
      <em>{{ item.num ?? idx + 1 }}</em>
      <h3>{{ item.title }}</h3>
      <p v-if="item.desc">
        <template v-for="(line, li) in splitLines(item.desc)" :key="li">
          <br v-if="li > 0">{{ line }}
        </template>
      </p>
      <i v-if="item.tag">{{ item.tag }}</i>
    </FiiStep>
  </FiiStep>
</template>
