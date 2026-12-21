"
GtRrMutexWatchdog reports a tracked mutex held for too long, so that the logs show who held it, where, and for how long, even after the holder has gone.

It watches a {{gtClass:GtRrTrackedMutex}}, wrapping either a Mutex or a Monitor, or any other object that answers a {{gtClass:GtRrTrackedMutexSnapshot}} to `snapshot`; its `monitor` is the object watched. {{gtClass:GtRemoteRunner}} watches its `sharedAccess`, a tracked mutex wrapping a Monitor, with one, see {{gtMethod:GtRemoteRunner>>#sharedAccessWatchdog}}, started and stopped with the runner.

When started, it arms the tracked mutex, see {{gtMethod:GtRrMutexWatchdog>>#armMonitor}}: the tracked mutex then records the release of each acquisition held for `maximumHold` or longer, with its exact total time. Stopping disarms it. With several watchdogs on one tracked mutex, the last one to arm or disarm it wins.

Every `pollInterval` (default 10 seconds) it checks the tracked mutex, see {{gtMethod:GtRrMutexWatchdog>>#check:at:}}:
- an acquisition held for `maximumHold` (default 60 seconds) or longer is reported with a {{gtClass:GtRrMutexHeldTooLongSignal}}, which carries the owner's name, priority and call stack, as a string of at most `stackFrameLimit` frames, and how many processes were waiting;
- while that same acquisition is held, it is reported again, with the next report number and a fresh stack, each time it is held for another multiple of `maximumHold`;
- once it has ended, a single {{gtClass:GtRrMutexLongHoldCompletedSignal}} reports its total time: exact from the tracked mutex's long-release record when that is of this acquisition, otherwise the longest time seen held, flagged as approximate;
- a long hold that began and ended between two checks, so was never reported while held, is reported by a {{gtClass:GtRrMutexLongHoldCompletedSignal}} with its exact total, a report count of 0 and an unknown owner.
Holds shorter than `maximumHold` are never reported, however many there are. The owner signals nothing: the tracked mutex only records its acquisitions, and its long releases.
A reported acquisition still held when the watchdog is stopped gets no completion signal.

The checks run in a plain forked process, not in the futures thread pool, which may be what is starved while the tracked mutex is held. It runs at {{gtMethod:GtRrMutexWatchdog class>>#defaultPriority}}, just above lowIOPriority: above all the runner's processes, so that it still runs while the image is CPU-bound, and below highIOPriority and timingPriority. An error in a check is emitted as a {{gtClass:GtRrMutexWatchdogErrorSignal}} and the process carries on. {{gtMethod:GtRrMutexWatchdog>>#stop}} wakes the process and ends it at once. As the millisecond clock restarts with the VM, a process left from before an image restart doesn't count as running and ends at its next wake; starting the watchdog again replaces it.

A nil `pollInterval` or `maximumHold`, or {{gtMethod:GtRrMutexWatchdog>>#disable}}, turns it off. If the watched object doesn't answer `snapshot`, e.g. it is a plain Monitor, it doesn't start and checks do nothing.

The stacks are printed with kernel methods only, see {{gtMethod:GtRrMutexWatchdog>>#printStackFrom:on:}}, so that they are available with RemoteRunner's baseline alone; an error while printing one gives a placeholder, and the signal is still emitted.

Examples drive a single check deterministically with {{gtMethod:GtRrMutexWatchdog>>#checkAt:}}, giving the clock value, see {{gtClass:GtRrMutexWatchdogExamples}}.
"
Class {
	#name : #GtRrMutexWatchdog,
	#superclass : #Object,
	#instVars : [
		'monitor',
		'name',
		'pollInterval',
		'maximumHold',
		'stackFrameLimit',
		'priority',
		'process',
		'wakeSemaphore',
		'session',
		'reported',
		'reportCount',
		'nextReportMilliseconds',
		'lastHeldMilliseconds',
		'seenLongReleasedCount'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #defaults }
GtRrMutexWatchdog class >> defaultMaximumHold [
	^ 60 seconds
]

{ #category : #defaults }
GtRrMutexWatchdog class >> defaultPollInterval [
	^ 10 seconds
]

{ #category : #defaults }
GtRrMutexWatchdog class >> defaultPriority [
	"Answer the priority of the watchdog's process: just above lowIOPriority, see the class comment.
	The processes of the runner that hold sharedAccess run at or below userInterruptPriority, the futures thread pool below userSchedulingPriority, and its heartbeats and task timeout monitors at lowIOPriority, but they only wake briefly. Above them all, the watchdog still runs while the image is CPU-bound. It stays below highIOPriority and timingPriority, so it never delays I/O callbacks or the Delay scheduler"

	^ Processor lowIOPriority + 1
]

{ #category : #defaults }
GtRrMutexWatchdog class >> defaultStackFrameLimit [
	^ 100
]

{ #category : #'instance creation' }
GtRrMutexWatchdog class >> monitor: aTrackedMutex name: aString [
	^ self new
		monitor: aTrackedMutex;
		name: aString;
		yourself
]

{ #category : #actions }
GtRrMutexWatchdog >> armMonitor [
	"Note the monitor's current long-release record, so that only later long releases are reported, see #reportLongReleaseOf:except:, then have the monitor record the release of acquisitions held for maximumHold or longer. Noting first means a long release recorded once armed is never taken as already seen. If the snapshot fails, the record is noted at the first check instead, which reports the error.
	#start arms the monitor; examples that check with #checkAt: without starting the receiver arm it themselves"

	seenLongReleasedCount := [ monitor snapshot lastLongReleasedCount ]
			on: Error
			do: [ :ex | ex return: nil ].
	self setMonitorLongHold: maximumHold asMilliSeconds
]

{ #category : #testing }
GtRrMutexWatchdog >> canWatch [
	"Answer whether the monitor can be watched: it answers a snapshot, like GtRrTrackedMutex, unlike e.g. a plain Monitor"

	^ monitor notNil and: [ monitor respondsTo: #snapshot ]
]

{ #category : #checking }
GtRrMutexWatchdog >> check: aSnapshot at: aMillisecondClockValue [
	"Check aSnapshot of the monitor, as at aMillisecondClockValue, emitting the signals due:
	- while the reported acquisition is still held, report it again each time it is held for another multiple of maximumHold;
	- once it has ended, report its completion;
	- report the completion of a long hold that began and ended between two checks, see #reportLongReleaseOf:except:;
	- report an acquisition held for maximumHold or longer that isn't reported yet.
	Holds shorter than maximumHold are never reported"

	| held completedCount |
	reported
		ifNotNil: [ (aSnapshot isSameAcquisitionAs: reported)
				ifTrue: [ held := aSnapshot heldMillisecondsAt: aMillisecondClockValue.
					lastHeldMilliseconds := lastHeldMilliseconds max: held.
					held >= nextReportMilliseconds
						ifTrue: [ self report: aSnapshot heldMilliseconds: held ].
					^ self ].
			completedCount := reported acquisitionCount.
			self reportCompletedFrom: aSnapshot ].
	self reportLongReleaseOf: aSnapshot except: completedCount.
	aSnapshot isHeld ifFalse: [ ^ self ].
	held := aSnapshot heldMillisecondsAt: aMillisecondClockValue.
	held < maximumHold asMilliSeconds ifTrue: [ ^ self ].
	reported := aSnapshot.
	reportCount := 0.
	self report: aSnapshot heldMilliseconds: held
]

{ #category : #checking }
GtRrMutexWatchdog >> checkAt: aMillisecondClockValue [
	"Check the monitor once, as at aMillisecondClockValue (a Time class>>#millisecondClockValue), emitting the signals due, see #check:at:.
	Examples call this with a chosen clock value, to check deterministically; the receiver's process uses #checkNow.
	Does nothing if the receiver is disabled or the monitor can't be watched, see #canWatch"

	(self isEnabled and: [ self canWatch ]) ifFalse: [ ^ self ].
	self check: monitor snapshot at: aMillisecondClockValue
]

{ #category : #checking }
GtRrMutexWatchdog >> checkGuarded [
	"Check the monitor once, now, see #checkNow. An error ends this check only: it is emitted as a GtRrMutexWatchdogErrorSignal, and the receiver's process carries on with its next check"

	[ self checkNow ]
		on: Error
		do: [ :ex | 
			self reportError: ex.
			ex return: nil ]
]

{ #category : #checking }
GtRrMutexWatchdog >> checkNow [
	"Check the monitor once, now, see #check:at:. The clock is read after the snapshot, so never before the snapshot's acquiredAt.
	Does nothing if the receiver is disabled or the monitor can't be watched, see #canWatch"

	| snapshot |
	(self isEnabled and: [ self canWatch ]) ifFalse: [ ^ self ].
	snapshot := monitor snapshot.
	self check: snapshot at: Time millisecondClockValue
]

{ #category : #private }
GtRrMutexWatchdog >> continuesOn: aSemaphore [
	"Answer whether the process waiting on aSemaphore is still the receiver's process: it wasn't stopped, nor restarted, and the image hasn't been restarted since it started.
	The millisecond clock restarts with the VM, so acquisitions recorded before the restart can't be measured"

	^ wakeSemaphore == aSemaphore and: [ session == Smalltalk session ]
]

{ #category : #actions }
GtRrMutexWatchdog >> disable [
	"Stop the receiver and keep it from starting again, until a maximumHold is set"

	maximumHold := nil.
	self stop
]

{ #category : #actions }
GtRrMutexWatchdog >> disarmMonitor [
	"Have the monitor no longer record long releases. With several watchdogs on one monitor, the last one to arm or disarm it wins"

	self setMonitorLongHold: nil
]

{ #category : #ui }
GtRrMutexWatchdog >> gtSummaryFor: aView [
	<gtView>
	^ aView columnedList
		title: 'Summary';
		priority: 10;
		items: [ {'Name' -> name.
				'Running' -> self isRunning.
				'Enabled' -> self isEnabled.
				'Can watch' -> self canWatch.
				'Monitor' -> monitor.
				'Poll interval' -> pollInterval.
				'Maximum hold' -> maximumHold.
				'Priority' -> priority.
				'Stack frame limit' -> stackFrameLimit.
				'Process' -> process.
				'Reported acquisition' -> reported.
				'Report count' -> reportCount.
				'Longest seen held (ms)' -> lastHeldMilliseconds.
				'Last long release seen' -> seenLongReleasedCount} ];
		column: 'Property' text: #key;
		column: 'Value'
			text: [ :each | each value ifNil: [ '' ] ifNotNil: [ :value | value printString ] ];
		send: #value
]

{ #category : #initialization }
GtRrMutexWatchdog >> initialize [
	super initialize.
	name := 'monitor'.
	pollInterval := self class defaultPollInterval.
	maximumHold := self class defaultMaximumHold.
	stackFrameLimit := self class defaultStackFrameLimit.
	priority := self class defaultPriority.
	self resetReport
]

{ #category : #testing }
GtRrMutexWatchdog >> isEnabled [
	"Answer whether the receiver has a positive poll interval and maximum hold, see #disable"

	^ pollInterval notNil
		and: [ maximumHold notNil
				and: [ pollInterval asMilliSeconds > 0 and: [ maximumHold asMilliSeconds > 0 ] ] ]
]

{ #category : #testing }
GtRrMutexWatchdog >> isReporting [
	"Answer whether the receiver has reported an acquisition that it hasn't yet seen end"

	^ reported notNil
]

{ #category : #testing }
GtRrMutexWatchdog >> isRunning [
	"Answer whether the receiver's process is running in this session of the image. A process left from before the image was restarted ends at its next wake, see #continuesOn:, and doesn't count"

	^ process notNil
		and: [ process isTerminated not and: [ session == Smalltalk session ] ]
]

{ #category : #accessing }
GtRrMutexWatchdog >> maximumHold [
	"Answer the Duration from which an acquisition is reported as held too long, or nil if the receiver is disabled"

	^ maximumHold
]

{ #category : #accessing }
GtRrMutexWatchdog >> maximumHold: aDurationOrNil [
	"Report acquisitions held for aDurationOrNil or longer. nil disables the receiver: it no longer checks, and doesn't start.
	A running receiver re-arms the monitor with the new maximum, or stops if disabled"

	maximumHold := aDurationOrNil.
	self isRunning ifFalse: [ ^ self ].
	self isEnabled
		ifTrue: [ self setMonitorLongHold: maximumHold asMilliSeconds ]
		ifFalse: [ self stop ]
]

{ #category : #accessing }
GtRrMutexWatchdog >> monitor [
	"Answer the watched tracked mutex, e.g. a GtRrTrackedMutex"

	^ monitor
]

{ #category : #accessing }
GtRrMutexWatchdog >> monitor: aTrackedMutex [
	"Watch aTrackedMutex, an object that answers a GtRrTrackedMutexSnapshot to #snapshot like GtRrTrackedMutex. Another object, e.g. a plain Monitor, is ignored"

	monitor := aTrackedMutex
]

{ #category : #accessing }
GtRrMutexWatchdog >> name [
	"Answer the name of the watched monitor, used in the signals, e.g. 'GtRemoteRunner sharedAccess'"

	^ name
]

{ #category : #accessing }
GtRrMutexWatchdog >> name: aString [
	name := aString
]

{ #category : #private }
GtRrMutexWatchdog >> nameOf: aProcessOrNil [
	^ aProcessOrNil ifNil: [ '' ] ifNotNil: [ aProcessOrNil name asString ]
]

{ #category : #accessing }
GtRrMutexWatchdog >> pollInterval [
	"Answer the Duration between two checks of the monitor, or nil if the receiver is disabled"

	^ pollInterval
]

{ #category : #accessing }
GtRrMutexWatchdog >> pollInterval: aDurationOrNil [
	"Check the monitor every aDurationOrNil. nil disables the receiver: it no longer checks, and doesn't start.
	A running receiver uses the new interval after its current wait, or stops if disabled"

	pollInterval := aDurationOrNil.
	(self isRunning and: [ self isEnabled not ]) ifTrue: [ self stop ]
]

{ #category : #private }
GtRrMutexWatchdog >> printMethodOf: aContext on: aStream [
	"Print the method of aContext as Receiver(MethodClass)>>selector, prefixed with '[] in ' for each block that encloses the executed code. The receiver's class is read without sending it #class, as it can be a proxy; a method without a class is printed as if of the receiver's class"

	| code receiverClass methodClass |
	code := aContext method.
	[ code isCompiledBlock ]
		whileTrue: [ aStream nextPutAll: '[] in '.
			code := code outerCode ].
	receiverClass := aContext objectClass: aContext receiver.
	methodClass := code methodClass ifNil: [ receiverClass ].
	aStream nextPutAll: receiverClass name.
	receiverClass == methodClass
		ifFalse: [ aStream
				nextPut: $(;
				nextPutAll: methodClass name;
				nextPut: $) ].
	aStream
		nextPutAll: '>>';
		nextPutAll: code selector asString
]

{ #category : #printing }
GtRrMutexWatchdog >> printOn: aStream [
	super printOn: aStream.
	aStream
		<< '(';
		<< name asString;
		<< (self isRunning ifTrue: [ ', running' ] ifFalse: [ ', stopped' ]).
	self isEnabled ifFalse: [ aStream << ', disabled' ].
	self isReporting
		ifTrue: [ aStream
				<< ', reporting #';
				print: reported acquisitionCount ].
	aStream << ')'
]

{ #category : #private }
GtRrMutexWatchdog >> printStackFrom: aContext on: aStream [
	"Print the stack from aContext on aStream, one method per line, see #printMethodOf:on:, at most stackFrameLimit frames, followed by a line if more frames aren't shown.
	Only kernel methods are used, so that this works in an image with RemoteRunner's baseline only"

	| contexts |
	contexts := aContext stackOfSize: stackFrameLimit.
	contexts
		do: [ :each | self printMethodOf: each on: aStream ]
		separatedBy: [ aStream cr ].
	(contexts notEmpty and: [ contexts last sender notNil ])
		ifTrue: [ aStream
				cr;
				nextPutAll: '-- and more not shown --' ]
]

{ #category : #accessing }
GtRrMutexWatchdog >> priority [
	"Answer the priority of the receiver's process, see the class-side #defaultPriority"

	^ priority
]

{ #category : #accessing }
GtRrMutexWatchdog >> priority: anInteger [
	"Run the receiver's process at anInteger, from the next start"

	priority := anInteger
]

{ #category : #accessing }
GtRrMutexWatchdog >> process [
	"Answer the receiver's process, or nil if it isn't running"

	^ process
]

{ #category : #private }
GtRrMutexWatchdog >> report: aSnapshot heldMilliseconds: anInteger [
	"Emit a GtRrMutexHeldTooLongSignal for the acquisition of aSnapshot, held for anInteger milliseconds, and note when to report it again: once it is held for the next multiple of maximumHold.
	The state is updated first, so that an error while emitting doesn't repeat the report. The stack capture answers a placeholder on error, see #stackStringOf:, so the signal is still emitted"

	| maximumMilliseconds owner |
	maximumMilliseconds := maximumHold asMilliSeconds.
	reportCount := reportCount + 1.
	lastHeldMilliseconds := anInteger.
	nextReportMilliseconds := (anInteger // maximumMilliseconds + 1)
			* maximumMilliseconds.
	owner := aSnapshot ownerProcess.
	GtRrMutexHeldTooLongSignal new
		monitorName: name;
		acquisitionCount: aSnapshot acquisitionCount;
		heldMilliseconds: anInteger;
		reportNumber: reportCount;
		ownerName: (self nameOf: owner);
		ownerPriority: (owner ifNotNil: [ owner priority ]);
		waitingCount: aSnapshot waitingCount;
		ownerStack: (self stackStringOf: owner);
		emit
]

{ #category : #private }
GtRrMutexWatchdog >> reportCompletedFrom: aSnapshot [
	"Emit a GtRrMutexLongHoldCompletedSignal for the reported acquisition, which aSnapshot shows has ended, and forget it.
	The total is exact when the long-release record of aSnapshot is that of the reported acquisition: the record is then noted as seen before emitting, so that an error while emitting doesn't report it again as an unseen long hold. Otherwise it wasn't recorded or a later long release overwrote it, and the total is the longest time the receiver saw the acquisition held, a lower bound flagged as approximate"

	| exact signal |
	exact := aSnapshot heldMillisecondsOfLongReleased: reported.
	exact ifNotNil: [ seenLongReleasedCount := reported acquisitionCount ].
	signal := GtRrMutexLongHoldCompletedSignal new
			monitorName: name;
			acquisitionCount: reported acquisitionCount;
			heldMilliseconds: (exact ifNil: [ lastHeldMilliseconds ]);
			isApproximate: exact isNil;
			ownerName: (self nameOf: reported ownerProcess);
			reportCount: reportCount;
			yourself.
	self resetReport.
	signal emit
]

{ #category : #accessing }
GtRrMutexWatchdog >> reportCount [
	"Answer how many times the acquisition being reported has been reported, 0 if none is"

	^ reportCount
]

{ #category : #private }
GtRrMutexWatchdog >> reportError: anError [
	"Emit a GtRrMutexWatchdogErrorSignal for anError, which ended a check. Only its description and stack are kept, as strings.
	An error while building or emitting the signal, e.g. from a failing logger, is ignored, so that it can't end the receiver's process"

	[ GtRrMutexWatchdogErrorSignal new
		monitorName: name;
		errorDescription: anError description;
		errorStack: (self stackStringFrom: anError signalerContext);
		emit ] on: Error do: [ :ex | ex return: nil ]
]

{ #category : #private }
GtRrMutexWatchdog >> reportLongReleaseOf: aSnapshot except: aCompletedCountOrNil [
	"Emit a GtRrMutexLongHoldCompletedSignal for a long hold that began and ended between two checks, so was never reported: the long-release record of aSnapshot is of an acquisition the receiver hasn't seen recorded before, other than aCompletedCountOrNil, the reported acquisition whose completion was just reported. Its total is exact; its owner is unknown, as the monitor records none for it.
	Only the last long release is recorded, so of several between two checks, only the last is reported. A record of a hold shorter than maximumHold, made for another watchdog, is ignored"

	| count held |
	count := aSnapshot lastLongReleasedCount.
	seenLongReleasedCount ifNil: [ ^ seenLongReleasedCount := count ].
	count = seenLongReleasedCount ifTrue: [ ^ self ].
	seenLongReleasedCount := count.
	count = aCompletedCountOrNil ifTrue: [ ^ self ].
	held := aSnapshot lastLongHeldMilliseconds.
	(held notNil and: [ held >= maximumHold asMilliSeconds ]) ifFalse: [ ^ self ].
	GtRrMutexLongHoldCompletedSignal new
		monitorName: name;
		acquisitionCount: count;
		heldMilliseconds: held;
		isApproximate: false;
		ownerName: 'unknown';
		reportCount: 0;
		emit
]

{ #category : #private }
GtRrMutexWatchdog >> resetReport [
	"Forget the acquisition being reported, if any"

	reported := nil.
	reportCount := 0.
	nextReportMilliseconds := nil.
	lastHeldMilliseconds := nil
]

{ #category : #private }
GtRrMutexWatchdog >> runOn: aSemaphore [
	"The loop of the receiver's process: check the monitor every pollInterval, until the receiver is stopped or disabled, or the image restarted, see #continuesOn:.
	#stop signals aSemaphore, so the process ends promptly rather than after its wait"

	| interval |
	[ (self continuesOn: aSemaphore) and: [ self isEnabled ] ]
		whileTrue: [ interval := pollInterval.
			interval
				ifNotNil: [ aSemaphore waitTimeoutMilliseconds: interval asMilliSeconds ].
			(self continuesOn: aSemaphore) ifTrue: [ self checkGuarded ] ]
]

{ #category : #private }
GtRrMutexWatchdog >> setMonitorLongHold: anIntegerOrNil [
	"Have the monitor record the release of acquisitions held for anIntegerOrNil milliseconds or longer, or none if nil, see GtRrTrackedMutex>>#longHoldMilliseconds:. A monitor without a long-release record is left alone"

	(monitor respondsTo: #longHoldMilliseconds:)
		ifTrue: [ monitor longHoldMilliseconds: anIntegerOrNil ]
]

{ #category : #accessing }
GtRrMutexWatchdog >> stackFrameLimit [
	"Answer the maximum number of frames of the owner's stack included in a GtRrMutexHeldTooLongSignal"

	^ stackFrameLimit
]

{ #category : #accessing }
GtRrMutexWatchdog >> stackFrameLimit: anInteger [
	stackFrameLimit := anInteger
]

{ #category : #private }
GtRrMutexWatchdog >> stackStringFrom: aContextOrNil [
	"Answer the stack from aContextOrNil as a String, see #printStackFrom:on:.
	An error while printing answers a placeholder instead, so that the signal carrying the stack is still emitted"

	aContextOrNil ifNil: [ ^ '' ].
	^ [ String
		streamContents: [ :stream | self printStackFrom: aContextOrNil on: stream ] ]
		on: Error
		do: [ :ex | ex return: '<stack unavailable: ' , ex description , '>' ]
]

{ #category : #private }
GtRrMutexWatchdog >> stackStringOf: aProcessOrNil [
	"Answer the call stack of aProcessOrNil as a String, from where it is suspended (preempted or waiting), see #stackStringFrom:.
	An error answers a placeholder instead, so that the signal carrying the stack is still emitted"

	aProcessOrNil ifNil: [ ^ '' ].
	^ [ aProcessOrNil == Processor activeProcess
		ifTrue: [ self stackStringFrom: thisContext ]
		ifFalse: [ self stackStringFrom: aProcessOrNil suspendedContext ] ]
		on: Error
		do: [ :ex | ex return: '<stack unavailable: ' , ex description , '>' ]
]

{ #category : #actions }
GtRrMutexWatchdog >> start [
	"Arm the monitor, see #armMonitor, and fork the receiver's process, which checks the monitor every pollInterval, see #runOn:.
	Does nothing if it is already running, if the receiver is disabled, or if the monitor can't be watched, e.g. it is a plain Monitor, see #canWatch. A process left from before an image restart is stopped first.
	The process is a plain forked one, not a future: the futures thread pool may be what is starved when the monitor is held too long"
	| semaphore |
	self isRunning ifTrue: [^self].
	self stop.
	(self isEnabled and: [self canWatch]) ifFalse: [^self].
	self resetReport.
	self armMonitor.
	semaphore := Semaphore new.
	wakeSemaphore := semaphore.
	session := Smalltalk session.
	process := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrMutexWatchdog: ' , name asString
				do: [self runOn: semaphore]
]

{ #category : #actions }
GtRrMutexWatchdog >> stop [
	"Stop the receiver's process, if it has one, wait for it to end, and disarm the monitor, see #disarmMonitor.
	Signalling its semaphore wakes the process, and as it runs at a higher priority than the caller it ends at once; if it doesn't, e.g. the caller has a higher priority, it is terminated, so no process is left behind. Called from the receiver's own process, e.g. by a logger of one of its signals, the process ends once the current check is done.
	A reported acquisition that is still held when the receiver stops gets no completion signal"

	| oldProcess oldSemaphore |
	oldProcess := process.
	oldSemaphore := wakeSemaphore.
	process := nil.
	wakeSemaphore := nil.
	oldProcess ifNil: [ ^ self ].
	self disarmMonitor.
	oldSemaphore ifNotNil: [ oldSemaphore signal ].
	oldProcess == Processor activeProcess ifTrue: [ ^ self ].
	oldProcess isTerminated ifFalse: [ oldProcess terminate ]
]
