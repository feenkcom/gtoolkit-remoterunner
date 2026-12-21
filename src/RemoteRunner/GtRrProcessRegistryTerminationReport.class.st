"
I report what {{gtMethod:GtRrProcessRegistry>>#suspendAll}} or {{gtMethod:GtRrProcessRegistry>>#terminateAll}} did: the processes suspended or terminated, the promises cancelled hard, the entries given up after the termination timeout, the errors signalled while doing so, the processes and promises still alive afterwards, and how many rounds it took.
"
Class {
	#name : #GtRrProcessRegistryTerminationReport,
	#superclass : #Object,
	#instVars : [
		'terminatedProcesses',
		'cancelledPromises',
		'survivors',
		'errors',
		'rounds',
		'suspendedProcesses',
		'waitingLists',
		'pendingPromises',
		'timeouts',
		'deadline',
		'leftoverProcesses',
		'leftoverPromises'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addCancelledPromise: anAsyncPromise [
	cancelledPromises add: anAsyncPromise
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addError: anError of: aProcessOrPromise [
	errors add: aProcessOrPromise -> anError
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addLeftoverProcess: aProcess [
	leftoverProcesses add: aProcess
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addLeftoverPromise: anAsyncPromise [
	leftoverPromises add: anAsyncPromise
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addPendingPromise: anAsyncPromise [
	pendingPromises add: anAsyncPromise
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addSuspendedProcess: aProcess waitingOn: aListOrNil [
	"Record aProcess as suspended, with aListOrNil, the list it was on, as answered by Process>>#suspend, e.g. the Semaphore it was waiting on"
	suspendedProcesses add: aProcess.
	aListOrNil ifNotNil: [waitingLists at: aProcess put: aListOrNil]
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addTerminatedProcess: aProcess [
	terminatedProcesses add: aProcess
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> addTimeoutOf: aProcessOrPromise helper: aHelperProcess [
	timeouts add: aProcessOrPromise -> aHelperProcess
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> budget: aDuration [
	"Give the terminations and cancellations reported to the receiver aDuration in total, from now, see #waitTimeFor:"
	deadline := Time millisecondClockValue + aDuration asMilliSeconds
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> cancelledPromises [
	^cancelledPromises
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> errors [
	"Answer associations of a process or promise with the error signalled by #terminate or #cancelHard itself.
	An error signalled inside an unwind block of a terminated process is signalled in that process, and isn't captured here"
	^errors
]

{ #category : #ui }
GtRrProcessRegistryTerminationReport >> gtSummaryFor: aView [
	<gtView>
	^(aView columnedList)
		title: 'Summary';
		priority: 10;
		items: 
				[
				{'Rounds' -> rounds.
				'Suspended processes' -> suspendedProcesses.
				'Pending promises' -> pendingPromises.
				'Terminated processes' -> terminatedProcesses.
				'Cancelled promises' -> cancelledPromises.
				'Survivors' -> survivors.
				'Timeouts' -> timeouts.
				'Errors' -> errors}];
		column: 'Property' text: #key;
		column: 'Value'
			text: 
				[:each |
				each value isCollection
					ifTrue: [each value size printString]
					ifFalse: [each value printString]];
		send: #value
]

{ #category : #adding }
GtRrProcessRegistryTerminationReport >> incrementRounds [
	rounds := rounds + 1
]

{ #category : #initialization }
GtRrProcessRegistryTerminationReport >> initialize [
	super initialize.
	terminatedProcesses := OrderedCollection new.
	cancelledPromises := OrderedCollection new.
	suspendedProcesses := OrderedCollection new.
	waitingLists := IdentityDictionary new.
	pendingPromises := OrderedCollection new.
	survivors := #().
	errors := OrderedCollection new.
	timeouts := OrderedCollection new.
	leftoverProcesses := OrderedCollection new.
	leftoverPromises := OrderedCollection new.
	rounds := 0
]

{ #category : #testing }
GtRrProcessRegistryTerminationReport >> isPastDeadline [
	"Answer whether the budget, if any, see #budget:, is used up"
	^deadline notNil and: [Time millisecondClockValue >= deadline]
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> leftoverProcesses [
	"Answer the processes not terminated because the budget was used up, see #budget:. GtRrProcessRegistry>>#terminateSuspended hands them to a background process, which terminates them after it returns; they are also survivors"
	^leftoverProcesses
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> leftoverPromises [
	"Answer the promises not cancelled because the budget was used up, see #budget:. GtRrProcessRegistry>>#terminateSuspended hands them to a background process, which cancels them after it returns; they are also survivors"
	^leftoverPromises
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> pendingPromises [
	"Answer the promises recorded, not cancelled, by GtRrProcessRegistry>>#suspendAll, for GtRrProcessRegistry>>#terminateSuspended to cancel"
	^pendingPromises
]

{ #category : #printing }
GtRrProcessRegistryTerminationReport >> printOn: aStream [
	super printOn: aStream.
	aStream
		<< '(';
		print: suspendedProcesses size;
		<< ' suspended, ';
		print: pendingPromises size;
		<< ' pending, ';
		print: terminatedProcesses size;
		<< ' terminated, ';
		print: cancelledPromises size;
		<< ' cancelled, ';
		print: survivors size;
		<< ' survivors, ';
		print: timeouts size;
		<< ' timeouts, ';
		print: errors size;
		<< ' errors)'
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> rounds [
	"Answer how many rounds found entries to cancel or terminate"
	^rounds
]

{ #category : #printing }
GtRrProcessRegistryTerminationReport >> summary [
	"Answer a one-line summary of the receiver, as logged by GtRrProcessRegistrySignal"
	^String streamContents: 
			[:aStream |
			aStream
				print: rounds;
				<< ' rounds, ';
				print: suspendedProcesses size;
				<< ' suspended, ';
				print: pendingPromises size;
				<< ' pending, ';
				print: terminatedProcesses size;
				<< ' terminated, ';
				print: cancelledPromises size;
				<< ' cancelled, ';
				print: survivors size;
				<< ' survivors, ';
				print: timeouts size;
				<< ' timeouts, ';
				print: errors size;
				<< ' errors']
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> survivors [
	"Answer the processes still not terminated and the promises still not settled after the last round, the active process excepted"
	^survivors
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> survivors: aCollection [
	survivors := aCollection
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> suspendedProcesses [
	"Answer the processes suspended by GtRrProcessRegistry>>#suspendAll"
	^suspendedProcesses
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> terminatedProcesses [
	^terminatedProcesses
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> timeouts [
	"Answer associations of a process or promise whose termination or cancellation didn't end within the timeout with the helper process still running it, see GtRrProcessRegistry>>#terminationTimeout"
	^timeouts
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> waitTimeFor: aDuration [
	"Answer how long to wait for one termination or cancellation given aDuration per entry: aDuration, or what is left of the budget if that is shorter"
	deadline ifNil: [^aDuration].
	^aDuration
		min: (deadline - Time millisecondClockValue max: 0) milliSeconds
]

{ #category : #accessing }
GtRrProcessRegistryTerminationReport >> waitingLists [
	"Answer the suspended processes that were on a list, e.g. waiting on a Semaphore, each with that list"
	^waitingLists
]
