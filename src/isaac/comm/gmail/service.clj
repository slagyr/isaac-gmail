(ns isaac.comm.gmail.service
  "Server-owned pull scheduling for registered Gmail comm slots."
  (:require
    [isaac.comm.gmail.pull :as pull]
    [isaac.foundation.component.factory :as factory]
    [isaac.foundation.component.protocol :as component]
    [isaac.foundation.component.registry :as registry]
    [isaac.foundation.runner :as runner]))

(defonce ^:private component-running? (atom false))

(defn- running? []
  (or @component-running? (runner/running?)))

(defn- reconcile! []
  (when (running?)
    (let [slices (registry/registrations-for :gmail)
          pull-slice (some #(let [slice @(.-cfg %)]
                              (when (pull/pull-mode? {:comms {:gmail slice}}) slice)) slices)]
      (pull/stop!)
      (when pull-slice
        (pull/start! {:comms {:gmail pull-slice}})))))

(defn register-comm! [comm]
  (registry/register! :gmail comm)
  (reconcile!))

(defn update-comm! [comm _old _new]
  (registry/register! :gmail comm)
  (reconcile!))

(defn unregister-comm! [comm]
  (registry/deregister! :gmail comm)
  (reconcile!))

(deftype GmailComponent []
  component/Component
  (start [this]
    (reset! component-running? true)
    (reconcile!)
    this)
  (stop [this]
    (reset! component-running? false)
    (pull/stop!)
    this))

(defmethod factory/create :gmail [_ _ctx]
  (->GmailComponent))
