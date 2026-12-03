Feature: Gmail pull mode
  On hosts with no Pub/Sub push, gmail/mode :pull schedules an interval task
  on the shared scheduler that walks history from the stored cursor the same
  way the watch handler does — same gating, routes, and labels. No watch is
  registered, no Pub/Sub topic, no door required; login alone suffices. A
  first tick with no stored cursor seeds it from the newest history id and
  backfills nothing. A failed tick logs a warning and never fails the module;
  the next tick retries. Bean: isaac-u80t.

  The pull task belongs to the comm slot, not to module on-load: server boot
  starts it, a config change to gmail/mode starts or stops it, server stop
  cancels it. A pull-mode comm that cannot schedule its task says why at
  warn. Bean: isaac-igxh.

  Background:
    Given default Grover setup in "/test/gmail-pull"
    And config:
      | log.output                | memory           |
      | google.marigold.project    | marigold         |
      | comms.gmail.gmail/account | isaac@marigold.example |
      | comms.gmail.gmail/crew    | main             |
      | sessions.naming-strategy  | sequential       |
      | gmail-routes.team.order      | 90            |
      | gmail-routes.team.match.from | *@marigold.example |
      | gmail-routes.team.action     | converse      |
    And the google auth store has access "at-1" and refresh "rt-1"

  Scenario: a pull tick with two new INBOX messages gates and routes them like a push
    Given the gmail history cursor is "1000"
    And config:
      | comms.gmail.gmail/mode | pull |
    And the Gmail API history since "1000" adds messages:
      | id  | threadId |
      | m-1 | t-1      |
      | m-2 | t-2      |
    And the Gmail API returns message "m-1":
      | from    | ada@marigold.example     |
      | to      | isaac@marigold.example    |
      | subject | Deploy window       |
      | body    | Can we ship Friday? |
    And the Gmail API returns message "m-2":
      | from    | ada@marigold.example  |
      | to      | isaac@marigold.example |
      | subject | Lunch            |
      | body    | Tacos?           |
    And the following model responses are queued:
      | model | type | content       |
      | echo  | text | Friday works. |
      | model | type | content       |
      | echo  | text | Yes.          |
    When the Gmail pull timer ticks
    Then session "gmail-t-1" has transcript matching:
      | type    | message.role | message.content                                    |
      | message | user         | #".*ada@marigold.example.*Deploy window.*ship Friday.*" |
      | message | assistant    | Friday works.                                      |
    And session "gmail-t-2" has transcript matching:
      | type    | message.role | message.content     |
      | message | user         | #".*Lunch.*Tacos.*" |
      | message | assistant    | Yes.                |
    And the gmail history cursor is "1042"

  Scenario: a pull tick that gets a server error from history.list retries on the next tick
    Given the gmail history cursor is "1000"
    And config:
      | comms.gmail.gmail/mode | pull |
    And the Gmail API history since "1000" fails with 500
    When the Gmail pull timer ticks
    Then the log has entries matching:
      | level | event               |
      | :warn | :gmail/pull-failed  |
    And the gmail history cursor is "1000"

    Given the Gmail API history since "1000" adds messages:
      | id  | threadId |
      | m-1 | t-1      |
    And the Gmail API returns message "m-1":
      | from    | ada@marigold.example  |
      | to      | isaac@marigold.example |
      | subject | Retry works      |
      | body    | Second try       |
    And the following model responses are queued:
      | model | type | content |
      | echo  | text | Got it. |
    When the Gmail pull timer ticks
    Then session "gmail-t-1" has transcript matching:
      | type    | message.role | message.content    |
      | message | user         | #".*Retry works.*" |
      | message | assistant    | Got it.             |

  Scenario: a first pull tick with no stored cursor seeds it from the newest history id without processing anything
    Given config:
      | comms.gmail.gmail/mode | pull |
    And the Gmail API inbox lists messages:
      | id  | threadId | historyId |
      | m-9 | t-9      | 3000      |
    When the Gmail pull timer ticks
    Then the gmail history cursor is "3000"
    And the session count is 0

  @wip
  Scenario: server boot in pull mode schedules the pull task without any module on-load
    Given config:
      | comms.gmail.gmail/mode             | pull  |
      | comms.gmail.gmail/pull-interval-ms | 60000 |
    When the config is reloaded
    Then the gmail scheduled tasks are empty
    When the gmail Isaac server boots
    Then no outbound HTTP request to "https://gmail.googleapis.com/gmail/v1/users/me/watch" was made
    And the gmail scheduled tasks include:
      | id          | interval-ms |
      | :gmail/pull | 60000       |
    When the Isaac server is stopped
    Then the gmail scheduled tasks are empty

  @wip
  Scenario: server boot in push mode (the default) schedules no pull task
    When the config is reloaded
    And the gmail Isaac server boots
    Then the gmail scheduled tasks are empty

  @wip
  Scenario: switching gmail/mode from push to pull on a running server schedules the pull task
    Given the gmail Isaac server boots
    And the gmail scheduled tasks are empty
    And config:
      | comms.gmail.gmail/mode             | pull  |
      | comms.gmail.gmail/pull-interval-ms | 60000 |
    When the config is reloaded
    Then the gmail scheduled tasks include:
      | id          | interval-ms |
      | :gmail/pull | 60000       |

  @wip
  Scenario: switching gmail/mode from pull to push on a running server cancels the pull task
    Given config:
      | comms.gmail.gmail/mode | pull |
    And the gmail Isaac server boots
    And config:
      | comms.gmail.gmail/mode | push |
    When the config is reloaded
    Then the gmail scheduled tasks are empty

  @wip
  Scenario: a pull-mode comm that cannot schedule its task logs why at warn
    Given config:
      | comms.gmail.gmail/mode | pull |
    And no shared scheduler is installed
    When the gmail Isaac server boots
    Then the log has entries matching:
      | level | event                   | reason        |
      | :warn | :gmail/pull-not-started | :no-scheduler |
