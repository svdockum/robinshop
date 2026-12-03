<script setup lang="ts">
import { formatDateTime, formatPoints, pointsLabel } from '~/utils/format'

useHead({ title: 'Saldo · Robin' })

const supabase = useSupabaseClient()
const { overview, refresh } = useOverview()
await useAsyncData('overview', () => refresh())

const { data: visits } = await useAsyncData('my-visits', async () => {
  const { data } = await supabase
    .from('visits')
    .select('id, started_at, ended_at, status, scans(points, quantity, removed_at)')
    .order('started_at', { ascending: false })
    .limit(20)
  return (data ?? []).map(v => ({
    ...v,
    items: v.scans.filter(s => !s.removed_at).reduce((n, s) => n + s.quantity, 0),
    points: v.scans.filter(s => !s.removed_at).reduce((n, s) => n + s.points * s.quantity, 0),
  }))
})

const balance = computed(() => overview.value?.balance)
/** Deel van het weektegoed dat nog over is: de balk loopt leeg bij elke scan. */
const leftPct = computed(() => {
  const b = balance.value
  if (!b || b.week_budget <= 0) return 0
  return Math.min(100, Math.round((b.week_left / b.week_budget) * 100))
})

const STATUS: Record<string, string> = { open: 'Bezig', closed: 'Afgerond', expired: 'Niet afgerond bij de kassa' }
</script>

<template>
  <div class="space-y-5 pt-2">
    <h1 class="text-5xl">Saldo</h1>

    <template v-if="balance">
      <SaldoCard :balance="balance" />

      <section class="card-groen">
        <p class="text-lg font-semibold">Deze week nog over</p>
        <p class="font-display text-4xl"><AnimatedNumber :value="balance.week_left" /> van {{ formatPoints(balance.week_budget) }} punten</p>
        <div class="mt-3 h-3 overflow-hidden rounded-full bg-beige/90" role="progressbar" :aria-valuenow="leftPct" aria-valuemin="0" aria-valuemax="100" aria-label="Deel van het weektegoed dat nog over is">
          <div class="h-full rounded-full bg-[#8fc4bd] transition-[width] duration-700" :style="{ width: `${leftPct}%` }" />
        </div>
        <p class="mt-3 text-sm">Elke maandag komen er {{ pointsLabel(balance.week_allowance) }} bij. Wat je deze week niet gebruikt, schuift door naar volgende week.</p>
      </section>

      <section v-if="balance.advance_this_week > 0" class="card">
        <p class="font-display text-3xl">Budget van volgende week gebruikt</p>
        <p class="mt-1 text-base">Je gebruikt deze week al {{ pointsLabel(balance.advance_this_week) }} van volgende week. Volgende week krijg je die punten dus niet nog een keer.</p>
      </section>
      <section v-else-if="balance.advance_last_week" class="card">
        <p class="font-display text-3xl">Vorige week vooruit gebruikt</p>
        <p class="mt-1 text-base">Vorige week gebruikte je het budget van deze week al. Deze week kun je daarom niet nog een keer vooruit.</p>
      </section>

      <section class="card">
        <dl class="grid grid-cols-2 gap-y-2 text-base">
          <dt>Jaarbudget</dt><dd class="text-right font-semibold">{{ pointsLabel(balance.year_budget) }}</dd>
          <dt>Per week</dt><dd class="text-right font-semibold">{{ pointsLabel(balance.week_allowance) }}</dd>
          <dt>Opgebouwd dit jaar</dt><dd class="text-right font-semibold">{{ pointsLabel(balance.accrued) }}</dd>
          <dt>Gebruikt dit jaar</dt><dd class="text-right font-semibold">{{ pointsLabel(balance.spent_year) }}</dd>
        </dl>
      </section>
    </template>

    <section>
      <h2 class="mb-3 text-4xl">Je bezoeken</h2>
      <p v-if="!visits?.length" class="text-lg">Nog geen bezoeken.</p>
      <ul v-else class="space-y-2">
        <li v-for="v in visits" :key="v.id" class="card flex items-center justify-between !py-4">
          <div>
            <p class="text-lg font-semibold">{{ formatDateTime(v.started_at) }}</p>
            <p class="text-sm">{{ v.items === 1 ? '1 product' : `${v.items} producten` }} · {{ STATUS[v.status] ?? v.status }}</p>
          </div>
          <span class="font-display text-3xl">−{{ formatPoints(v.points) }}</span>
        </li>
      </ul>
    </section>
  </div>
</template>
