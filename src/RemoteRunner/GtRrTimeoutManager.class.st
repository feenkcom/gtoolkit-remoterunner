"
The GtRrTimeoutManager is responsible for efficiently monitoring worker and job timeouts.

A single sorted collection of task and job contexts is maintained, sorted by absolute timeout time.  {{gtClass:TaskAtQueue}} is used to trigger a check when the next timeout could occur.


"
Class {
	#name : #GtRrTimeoutManager,
	#superclass : #Object,
	#instVars : [
		'remoteRunner',
		'contexts',
		'nextTimeout',
		'scheduleTask',
		'checkPending',
		'retryNotBefore',
		'stopped'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #'instance creation' }
GtRrTimeoutManager class >> remoteRunner: aGtRemoteRunner [

	^ self new remoteRunner: aGtRemoteRunner
]

{ #category : #adding }
GtRrTimeoutManager >> addContext: aGtRrContext [
	"Monitor the supplied context and update the next check under shared access."

	remoteRunner
		critical: [ aGtRrContext contextTimeoutTime
				ifNotNil: [ contexts add: aGtRrContext.
					stopped := false.
					self updateScheduledTask ] ]
]

{ #category : #private }
GtRrTimeoutManager >> checkTimeouts [
	"Check the queue and timeout contexts as required."
	remoteRunner isRunning ifFalse: [^self].
	self contextsForProcessing do: 
			[:context |
			[context scheduleTimeoutContext] on: Error
				do: 
					[:anError |
					anError freeze.
					GtRrProcessRegistry forkNamed: 'GtRrTimeoutManager timeout context error'
						do: [self error: anError printString]]]
]

{ #category : #'private - accessing' }
GtRrTimeoutManager >> contexts [

	^ contexts
]

{ #category : #private }
GtRrTimeoutManager >> contextsForProcessing [
	"Remove and answer the collection of contexts that have either:
	- expired, or
	- finished"
	| now index readyContexts |

	now := DateAndTime now.
	readyContexts := OrderedCollection new.
	remoteRunner critical: [
		"Iterate over the collection in reverse order
		as removing items near the end is cheaper."
		index := contexts size.
		[ index >= 1 ] whileTrue:
			[ | context |
			context := contexts at: index.
			context isFinished ifTrue:
				[ contexts removeAt: index ]
			ifFalse: [ context contextTimeoutTime <= now ifTrue:
				[ readyContexts add: context.
				contexts removeAt: index ] ].
			index := index - 1. ] ].
	^ readyContexts
]

{ #category : #private }
GtRrTimeoutManager >> finishCheck: aReservation retry: shouldRetry [
	remoteRunner
		critical: [ checkPending == aReservation ifFalse: [ ^ self ].
			checkPending := nil.
			stopped == true ifTrue: [ ^ self ].
			shouldRetry ifTrue: [ retryNotBefore := DateAndTime now + 1 second ].
			self updateScheduledTask ]
]

{ #category : #ui }
GtRrTimeoutManager >> gtContextsFor: aView [
	<gtView>

	^ aView columnedList
		title: 'Contexts';
		priority: 10;
		items: [ contexts ];
		column: 'Context' text: [ :item | item ];
		column: 'Expires' text: [ :item | item contextTimeoutTime ];
		actionUpdateButton
]

{ #category : #private }
GtRrTimeoutManager >> hasPendingCheck [
	"Existing managers can have the Boolean idle value from initialization."

	^ checkPending isNotNil and: [ checkPending ~~ false ]
]

{ #category : #initialization }
GtRrTimeoutManager >> initialize [
	super initialize.
	contexts := SortedCollection
			sortBlock: [ :a :b | a contextTimeoutTime < b contextTimeoutTime ]
]

{ #category : #accessing }
GtRrTimeoutManager >> remoteRunner [

	^ remoteRunner
]

{ #category : #accessing }
GtRrTimeoutManager >> remoteRunner: anObject [

	remoteRunner := anObject
]

{ #category : #private }
GtRrTimeoutManager >> removeScheduledTask [
	"Must be called within the runner's shared access."

	scheduleTask ifNotNil: [ self timerQueue removeTask: scheduleTask ].
	scheduleTask := nil.
	nextTimeout := nil
]

{ #category : #private }
GtRrTimeoutManager >> reportCheckError: anError [
	(AsyncFutureCancelled handles: anError) ifTrue: [^self].
	anError freeze.
	GtRrProcessRegistry forkNamed: 'GtRrTimeoutManager check error'
		do: [self error: anError printString]
]

{ #category : #private }
GtRrTimeoutManager >> scheduleCheckTimeouts [
	self scheduleCheckTimeoutsFor: nil
]

{ #category : #private }
GtRrTimeoutManager >> scheduleCheckTimeoutsFor: aTimerTask [
	"Coalesce requests while one check owns the reservation."

	| reservation |
	reservation := remoteRunner
			critical: [ aTimerTask
					ifNotNil: [ aTimerTask == scheduleTask ifFalse: [ ^ self ].
						scheduleTask := nil.
						nextTimeout := nil ].
				(stopped == true
					or: [ self hasPendingCheck or: [ remoteRunner isRunning not ] ])
					ifTrue: [ ^ self ].
				aTimerTask ifNil: [ self removeScheduledTask ].
				retryNotBefore := nil.
				checkPending := Object new ].
	[ self
		submitCheck: [ [ self checkTimeouts.
			self finishCheck: reservation retry: false ]
				ifCurtailed: [ self finishCheck: reservation retry: true ] ]
		onError: [ :anError | 
			self finishCheck: reservation retry: true.
			self reportCheckError: anError ] ]
		ifCurtailed: [ self finishCheck: reservation retry: true ]
]

{ #category : #accessing }
GtRrTimeoutManager >> size [
	"Answer the number of contexts being monitored"

	^ contexts size
]

{ #category : #'start - stop' }
GtRrTimeoutManager >> stop [
	"Stop scheduling checks until a context is added."

	remoteRunner
		critical: [ stopped := true.
			retryNotBefore := nil.
			self removeScheduledTask ]
]

{ #category : #private }
GtRrTimeoutManager >> submitCheck: aBlock onError: anErrorBlock [
	| promise |
	promise := GtRrProcessRegistry
				registerPromise: (aBlock asAsyncForkedFuture
						await: ((AsyncFutureExecutionConfiguration new)
								lowPriority;
								customGroup: #RunnerTimeoutManager)).
	promise then: [] otherwise: anErrorBlock
]

{ #category : #private }
GtRrTimeoutManager >> timerQueue [
	^ TaskAtQueue default
]

{ #category : #private }
GtRrTimeoutManager >> updateScheduledTask [
	"Must be called within the runner's shared access."

	self updateScheduledTaskNoEarlierThan: retryNotBefore
]

{ #category : #private }
GtRrTimeoutManager >> updateScheduledTaskNoEarlierThan: aRetryTime [
	"Must be called within shared access. Preserve the retry floor when contexts are added."
	| timeout task session |
	(stopped == true or: 
			[self hasPendingCheck
				or: [remoteRunner isRunning not or: [contexts isEmpty]]])
		ifTrue: [^self].
	timeout := contexts first contextTimeoutTime.
	aRetryTime ifNotNil: [timeout := timeout max: aRetryTime].
	timeout = nextTimeout ifTrue: [^self].
	self removeScheduledTask.
	session := Smalltalk session.
	task := TaskAtQueueTask valuable: 
					[session == Smalltalk session ifTrue: [self scheduleCheckTimeoutsFor: task]]
				at: timeout.
	self timerQueue schedule: task.
	scheduleTask := task.
	nextTimeout := timeout
]
